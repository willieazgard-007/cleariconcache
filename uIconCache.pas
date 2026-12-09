unit uIconCache;

{ ClearIconCache: the work itself. Refreshes the Windows icon cache so changed
  program icons (desktop shortcuts, taskbar, Start menu) show without a reboot.
  Windows 10 and 11, also works on 7/8.                          Delphi XE3

  Quick refresh  - ie4uinit.exe -show (Win10/11) or -ClearIconCache (older),
                   then tells Explorer that file icons have changed.
  Full rebuild   - closes Explorer, deletes the per-user icon cache files
                   (and the thumbnail cache if asked), closes Windows Search and
                   empties its AppIconCache (the icons of the Start menu search),
                   starts Explorer again.

  Only files of the current user are touched, so no admin rights are needed.
  See https://superuser.com/questions/499078/refresh-icon-cache-without-rebooting }

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes;

type
  // every step reports a line of plain text through this
  TLogEvent = procedure(const AText: string) of object;

// Windows build number (10240 = first Windows 10, 22000 = first Windows 11)
function WindowsBuild: Cardinal;

// e.g. 'Windows 11 (build 22631)'
function WindowsVersionText: string;

// True when an explorer.exe of this user's session is running
function ExplorerRunning: Boolean;

// runs ie4uinit and notifies the shell; True when it all ran
function QuickRefresh(ALog: TLogEvent): Boolean;

// closes Explorer, deletes the cache files, starts Explorer again;
// True when every cache file could be deleted
function FullRebuild(AThumbnails: Boolean; ALog: TLogEvent): Boolean;

implementation

uses
  Winapi.Messages,
  Winapi.ShlObj,
  Winapi.TlHelp32,
  Vcl.Forms;

const
  C_BUILD_WIN10 = 10240;
  C_BUILD_WIN11 = 22000;
  // the message the taskbar's hidden "Exit Explorer" menu item sends: Explorer
  // closes cleanly and Windows does not start it again by itself
  C_WM_EXIT_EXPLORER = WM_USER + 436;

type
  // RTL_OSVERSIONINFOW; GetVersionEx lies on Windows 10/11, RtlGetVersion does not
  TRtlOsVersionInfo = record
    dwOSVersionInfoSize: DWORD;
    dwMajorVersion: DWORD;
    dwMinorVersion: DWORD;
    dwBuildNumber: DWORD;
    dwPlatformId: DWORD;
    szCSDVersion: array [0 .. 127] of WideChar;
  end;

  TPidArray = array of DWORD;

function RtlGetVersion(var AInfo: TRtlOsVersionInfo): LongInt; stdcall; external 'ntdll.dll';

// not declared in the XE3 Winapi.Windows
function ProcessIdToSessionId(dwProcessId: DWORD; var pSessionId: DWORD): BOOL; stdcall;
  external kernel32 name 'ProcessIdToSessionId';

procedure DoLog(ALog: TLogEvent; const AText: string);
begin
  if Assigned(ALog) then
    ALog(AText);
end;

{ waits about AMs milliseconds while keeping the window responsive }
procedure Pause(AMs: Cardinal);
var
  Stop: Cardinal;
begin
  Stop := GetTickCount + AMs;
  while GetTickCount < Stop do
    begin
      Application.ProcessMessages;
      Sleep(20);
    end;
end;

function WindowsBuild: Cardinal;
var
  Info: TRtlOsVersionInfo;
begin
  FillChar(Info,SizeOf(Info),0);
  Info.dwOSVersionInfoSize := SizeOf(Info);
  if RtlGetVersion(Info) = 0 then
    Result := Info.dwBuildNumber
  else
    Result := 0;
end;

function WindowsVersionText: string;
var
  Info: TRtlOsVersionInfo;
begin
  FillChar(Info,SizeOf(Info),0);
  Info.dwOSVersionInfoSize := SizeOf(Info);
  if RtlGetVersion(Info) <> 0 then
    Exit('Windows (version unknown)');
  if Info.dwBuildNumber >= C_BUILD_WIN11 then
    Result := 'Windows 11'
  else if Info.dwMajorVersion >= 10 then
    Result := 'Windows 10'
  else
    Result := Format('Windows %d.%d',[Info.dwMajorVersion,Info.dwMinorVersion]);
  Result := Result + Format(' (build %d)',[Info.dwBuildNumber]);
end;

function WindowsDir: string;
var
  Buf: array [0 .. MAX_PATH] of Char;
begin
  SetString(Result,Buf,GetWindowsDirectory(Buf,Length(Buf)));
  Result := IncludeTrailingPathDelimiter(Result);
end;

function LocalAppDataDir: string;
var
  Buf: array [0 .. MAX_PATH] of Char;
begin
  if SHGetFolderPath(0,CSIDL_LOCAL_APPDATA,0,0,Buf) = S_OK then
    Result := IncludeTrailingPathDelimiter(Buf)
  else
    Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA'));
end;

{ the 64-bit ie4uinit on 64-bit Windows: this program is 32-bit, so System32
  would be redirected to SysWOW64; "Sysnative" reaches the real System32 }
function Ie4uinitPath: string;
begin
  Result := WindowsDir + 'Sysnative\ie4uinit.exe';
  if not FileExists(Result) then
    Result := WindowsDir + 'System32\ie4uinit.exe';
end;

{ starts a program hidden and waits for it (at most ATimeoutMs);
  False and the reason in AError when it could not be started or hung }
function RunAndWait(const AExe,AParams: string; ATimeoutMs: Cardinal;
  out AExitCode: DWORD; out AError: string): Boolean;
var
  Cmd: string;
  SI: TStartupInfo;
  PI: TProcessInformation;
  Stop: Cardinal;
begin
  Result := False;
  AExitCode := 0;
  AError := '';
  Cmd := '"' + AExe + '" ' + AParams;
  UniqueString(Cmd); // CreateProcessW may write to the command line
  FillChar(SI,SizeOf(SI),0);
  SI.cb := SizeOf(SI);
  SI.dwFlags := STARTF_USESHOWWINDOW;
  SI.wShowWindow := SW_HIDE;
  if not CreateProcess(nil,PChar(Cmd),nil,nil,False,CREATE_NO_WINDOW,nil,nil,SI,PI) then
    begin
      AError := SysErrorMessage(GetLastError);
      Exit;
    end;
  try
    Stop := GetTickCount + ATimeoutMs;
    while WaitForSingleObject(PI.hProcess,50) = WAIT_TIMEOUT do
      begin
        Application.ProcessMessages;
        if GetTickCount > Stop then
          begin
            AError := 'it did not finish in time';
            Exit;
          end;
      end;
    GetExitCodeProcess(PI.hProcess,AExitCode);
    Result := True;
  finally
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
  end;
end;

{ processes named AExeName in this user's session (other signed-in users are left alone) }
function SessionPids(const AExeName: string): TPidArray;
var
  Snap: THandle;
  Entry: TProcessEntry32;
  MySession,Session: DWORD;
begin
  SetLength(Result,0);
  if not ProcessIdToSessionId(GetCurrentProcessId,MySession) then
    MySession := 0;
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS,0);
  if Snap = INVALID_HANDLE_VALUE then
    Exit;
  try
    Entry.dwSize := SizeOf(Entry);
    if Process32First(Snap,Entry) then
      repeat
        if SameText(ExtractFileName(Entry.szExeFile),AExeName) and
          ProcessIdToSessionId(Entry.th32ProcessID,Session) and (Session = MySession) then
          begin
            SetLength(Result,Length(Result) + 1);
            Result[High(Result)] := Entry.th32ProcessID;
          end;
      until not Process32Next(Snap,Entry);
  finally
    CloseHandle(Snap);
  end;
end;

function ExplorerPids: TPidArray;
begin
  Result := SessionPids('explorer.exe');
end;

function ExplorerRunning: Boolean;
begin
  Result := Length(ExplorerPids) > 0;
end;

function WaitForExplorerGone(ATimeoutMs: Cardinal): Boolean;
var
  Stop: Cardinal;
begin
  Stop := GetTickCount + ATimeoutMs;
  repeat
    Result := not ExplorerRunning;
    if Result or (GetTickCount > Stop) then
      Exit;
    Pause(200);
  until False;
end;

{ asks Explorer to close; whatever is left after a few seconds is ended }
function StopExplorer(ALog: TLogEvent): Boolean;
var
  Tray: HWND;
  Pids: TPidArray;
  I: Integer;
  H: THandle;
begin
  Tray := FindWindow('Shell_TrayWnd',nil);
  if Tray <> 0 then
    begin
      DoLog(ALog,'Asking Explorer to close...');
      PostMessage(Tray,C_WM_EXIT_EXPLORER,0,0);
    end;
  Result := WaitForExplorerGone(8000);
  if Result then
    Exit;

  // folder windows in their own process, or an Explorer that did not listen
  Pids := ExplorerPids;
  DoLog(ALog,Format('Ending %d Explorer process(es) that are still running...',[Length(Pids)]));
  for I := 0 to High(Pids) do
    begin
      H := OpenProcess(PROCESS_TERMINATE,False,Pids[I]);
      if H <> 0 then
        try
          TerminateProcess(H,1);
        finally
          CloseHandle(H);
        end;
    end;
  Result := WaitForExplorerGone(5000);
end;

function StartExplorer(ALog: TLogEvent): Boolean;
var
  Cmd: string;
  SI: TStartupInfo;
  PI: TProcessInformation;
begin
  // Windows may already have started it again by itself
  if ExplorerRunning then
    begin
      DoLog(ALog,'Explorer is running again.');
      Exit(True);
    end;
  DoLog(ALog,'Starting Explorer...');
  Cmd := '"' + WindowsDir + 'explorer.exe"';
  UniqueString(Cmd);
  FillChar(SI,SizeOf(SI),0);
  SI.cb := SizeOf(SI);
  Result := CreateProcess(nil,PChar(Cmd),nil,nil,False,0,nil,PChar(WindowsDir),SI,PI);
  if Result then
    begin
      CloseHandle(PI.hThread);
      CloseHandle(PI.hProcess);
      Pause(1500);
      DoLog(ALog,'Explorer has been started (taskbar and desktop are back).');
    end
  else
    DoLog(ALog,'Explorer could not be started: ' + SysErrorMessage(GetLastError) +
      '. Press Ctrl+Shift+Esc, choose "Run new task" and type explorer.exe.');
end;

{ --- which programs have a file open (Windows Restart Manager, Vista and later) --- }

const
  CCH_RM_SESSION_KEY = 32;
  RM_ERROR_MORE_DATA = 234;

type
  TRmUniqueProcess = record
    dwProcessId: DWORD;
    ProcessStartTime: TFileTime;
  end;

  TRmProcessInfo = record
    Process: TRmUniqueProcess;
    strAppName: array [0 .. 255] of WideChar;
    strServiceShortName: array [0 .. 63] of WideChar;
    ApplicationType: DWORD;
    AppStatus: ULONG;
    TSSessionId: DWORD;
    bRestartable: BOOL;
  end;

  TRmProcessInfoArray = array of TRmProcessInfo;

// "delayed": rstrtmgr.dll is only loaded when a file turns out to be locked
{$WARN SYMBOL_PLATFORM OFF}
function RmStartSession(out pSessionHandle: DWORD; dwSessionFlags: DWORD;
  strSessionKey: PWideChar): DWORD; stdcall; external 'rstrtmgr.dll' delayed;
function RmRegisterResources(dwSessionHandle: DWORD; nFiles: UINT; rgsFilenames: PPWideChar;
  nApplications: UINT; rgApplications: Pointer; nServices: UINT;
  rgsServiceNames: PPWideChar): DWORD; stdcall; external 'rstrtmgr.dll' delayed;
function RmGetList(dwSessionHandle: DWORD; out pnProcInfoNeeded: UINT; var pnProcInfo: UINT;
  rgAffectedApps: Pointer; out lpdwRebootReasons: DWORD): DWORD; stdcall; external 'rstrtmgr.dll' delayed;
function RmEndSession(dwSessionHandle: DWORD): DWORD; stdcall; external 'rstrtmgr.dll' delayed;
{$WARN SYMBOL_PLATFORM ON}

{ 'a, b, c' }
function JoinList(AList: TStrings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to AList.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ', ';
      Result := Result + AList[I];
    end;
end;

{ names of the programs that have AFile open, added to AUsers (no doubles) }
procedure FileUsers(const AFile: string; AUsers: TStrings);
var
  Session: DWORD;
  Key: array [0 .. CCH_RM_SESSION_KEY] of WideChar;
  FileName: PWideChar;
  Needed,Count: UINT;
  Reasons: DWORD;
  Infos: TRmProcessInfoArray;
  Res: DWORD;
  I: Integer;
  Name: string;
begin
  try
    FillChar(Key,SizeOf(Key),0);
    if RmStartSession(Session,0,Key) <> ERROR_SUCCESS then
      Exit;
    try
      FileName := PWideChar(AFile);
      if RmRegisterResources(Session,1,@FileName,0,nil,0,nil) <> ERROR_SUCCESS then
        Exit;
      Count := 0;
      Res := RmGetList(Session,Needed,Count,nil,Reasons);
      if (Res <> RM_ERROR_MORE_DATA) or (Needed = 0) then
        Exit;
      SetLength(Infos,Needed + 4); // room for a program that opens it meanwhile
      Count := Length(Infos);
      if RmGetList(Session,Needed,Count,@Infos[0],Reasons) <> ERROR_SUCCESS then
        Exit;
      for I := 0 to Integer(Count) - 1 do
        begin
          Name := Trim(string(Infos[I].strAppName));
          if Name = '' then
            Name := Format('process %d',[Infos[I].Process.dwProcessId]);
          if AUsers.IndexOf(Name) < 0 then
            AUsers.Add(Name);
        end;
    finally
      RmEndSession(Session);
    end;
  except
    // no Restart Manager (very old Windows): just do not name the programs
  end;
end;

{ deletes one file; a file that is still in use is tried a few times and then
  skipped, and the programs that keep it open are added to AUsers }
function DeleteCacheFile(const AFile: string; ALog: TLogEvent; AUsers: TStrings): Boolean;
var
  Try_: Integer;
  Err: DWORD;
  Users: TStringList;
begin
  Result := False;
  // IconCache.db is hidden; a read-only flag would stop DeleteFile
  SetFileAttributes(PChar(AFile),FILE_ATTRIBUTE_NORMAL);
  for Try_ := 1 to 5 do
    begin
      if Winapi.Windows.DeleteFile(PChar(AFile)) then
        begin
          DoLog(ALog,'  deleted   ' + ExtractFileName(AFile));
          Exit(True);
        end;
      Err := GetLastError;
      if Err = ERROR_FILE_NOT_FOUND then
        Exit(True);
      Pause(300);
    end;
  if (Err = ERROR_SHARING_VIOLATION) or (Err = ERROR_LOCK_VIOLATION) or (Err = ERROR_ACCESS_DENIED) then
    begin
      Users := TStringList.Create;
      try
        FileUsers(AFile,Users);
        if Users.Count > 0 then
          begin
            DoLog(ALog,'  skipped   ' + ExtractFileName(AFile) + ' (in use by ' + JoinList(Users) + ')');
            for Try_ := 0 to Users.Count - 1 do
              if AUsers.IndexOf(Users[Try_]) < 0 then
                AUsers.Add(Users[Try_]);
          end
        else
          DoLog(ALog,'  skipped   ' + ExtractFileName(AFile) + ' (still in use)');
      finally
        Users.Free;
      end;
    end
  else
    DoLog(ALog,'  skipped   ' + ExtractFileName(AFile) + ' (' + SysErrorMessage(Err) + ')');
end;

{ deletes every file matching AMask in ADir; counts deleted and skipped files }
procedure DeleteMatching(const ADir,AMask: string; ALog: TLogEvent; AUsers: TStrings;
  var ADeleted,ASkipped: Integer);
var
  SR: TSearchRec;
  Files: TStringList;
  F: string;
begin
  Files := TStringList.Create;
  try
    if FindFirst(ADir + AMask,faAnyFile,SR) = 0 then
      try
        repeat
          if (SR.Attr and faDirectory) = 0 then
            Files.Add(ADir + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    for F in Files do
      if DeleteCacheFile(F,ALog,AUsers) then
        Inc(ADeleted)
      else
        Inc(ASkipped);
  finally
    Files.Free;
  end;
end;

{ --- Windows Search: the icons of the Start menu search --- }

const
  // Windows Search keeps them here; before Windows 10 version 2004 it was part of Cortana
  C_SEARCH_PACKAGES: array [0 .. 1] of string = ('Microsoft.Windows.Search_cw5n1h2txyewy',
    'Microsoft.Windows.Cortana_cw5n1h2txyewy');
  // the search process: SearchApp (Windows 10 2004 and later), SearchHost (Windows 11),
  // SearchUI (older Windows 10); Windows starts it again when the Start menu or search opens
  C_SEARCH_EXES: array [0 .. 2] of string = ('SearchApp.exe','SearchHost.exe','SearchUI.exe');

{ ends the Windows Search process of this user so it lets go of its icon files }
procedure StopSearch(ALog: TLogEvent);
var
  I,J,Count: Integer;
  Pids: TPidArray;
  H: THandle;
begin
  Count := 0;
  for I := Low(C_SEARCH_EXES) to High(C_SEARCH_EXES) do
    begin
      Pids := SessionPids(C_SEARCH_EXES[I]);
      for J := 0 to High(Pids) do
        begin
          H := OpenProcess(PROCESS_TERMINATE,False,Pids[J]);
          if H <> 0 then
            try
              if TerminateProcess(H,1) then
                Inc(Count);
            finally
              CloseHandle(H);
            end;
        end;
    end;
  if Count > 0 then
    begin
      DoLog(ALog,'Closed Windows Search (it starts again by itself).');
      Pause(1000);
    end;
end;

{ deletes every file and subfolder inside ADir (ADir itself stays); one log line
  per file would be hundreds, so only the files that could not be deleted are named }
procedure EmptyFolder(const ADir: string; ALog: TLogEvent; AUsers: TStrings;
  var ADeleted,ASkipped: Integer);
var
  SR: TSearchRec;
  Dirs,Files: TStringList;
  S: string;
begin
  Dirs := TStringList.Create;
  Files := TStringList.Create;
  try
    if FindFirst(ADir + '*',faAnyFile,SR) = 0 then
      try
        repeat
          if (SR.Name = '.') or (SR.Name = '..') then
            Continue;
          if (SR.Attr and faDirectory) <> 0 then
            Dirs.Add(ADir + SR.Name + '\')
          else
            Files.Add(ADir + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    for S in Files do
      begin
        SetFileAttributes(PChar(S),FILE_ATTRIBUTE_NORMAL);
        if Winapi.Windows.DeleteFile(PChar(S)) or (GetLastError = ERROR_FILE_NOT_FOUND) then
          Inc(ADeleted)
        else if DeleteCacheFile(S,ALog,AUsers) then // tries again, names who has it open
          Inc(ADeleted)
        else
          Inc(ASkipped);
      end;
    for S in Dirs do
      begin
        EmptyFolder(S,ALog,AUsers,ADeleted,ASkipped);
        RemoveDirectory(PChar(S)); // a folder with a skipped file in it stays
      end;
  finally
    Files.Free;
    Dirs.Free;
  end;
end;

{ empties the AppIconCache of Windows Search (the folder itself stays) }
procedure ClearSearchIcons(const ALocal: string; ALog: TLogEvent; AUsers: TStrings;
  var ADeleted,ASkipped: Integer);
var
  I,Deleted,Skipped: Integer;
  Dir: string;
  Stopped: Boolean;
begin
  Stopped := False;
  for I := Low(C_SEARCH_PACKAGES) to High(C_SEARCH_PACKAGES) do
    begin
      Dir := ALocal + 'Packages\' + C_SEARCH_PACKAGES[I] + '\LocalState\AppIconCache\';
      if not DirectoryExists(Dir) then
        Continue;
      if not Stopped then
        begin
          DoLog(ALog,'Deleting the Start menu search icons (AppIconCache)...');
          StopSearch(ALog);
          Stopped := True;
        end;
      Deleted := 0;
      Skipped := 0;
      EmptyFolder(Dir,ALog,AUsers,Deleted,Skipped);
      DoLog(ALog,Format('  deleted   %d search icon file(s)',[Deleted]));
      Inc(ADeleted,Deleted);
      Inc(ASkipped,Skipped);
    end;
end;

procedure NotifyShell(ALog: TLogEvent);
begin
  SHChangeNotify(SHCNE_ASSOCCHANGED,SHCNF_IDLIST,nil,nil);
  DoLog(ALog,'Told Explorer that file icons have changed.');
end;

function QuickRefresh(ALog: TLogEvent): Boolean;
var
  Exe,Params,Err: string;
  Code: DWORD;
begin
  Exe := Ie4uinitPath;
  if WindowsBuild >= C_BUILD_WIN10 then
    Params := '-show'
  else
    Params := '-ClearIconCache';
  if FileExists(Exe) then
    begin
      DoLog(ALog,'Running ' + Exe + ' ' + Params + ' ...');
      Result := RunAndWait(Exe,Params,30000,Code,Err);
      if Result then
        DoLog(ALog,Format('ie4uinit finished (exit code %d).',[Code]))
      else
        DoLog(ALog,'ie4uinit could not be run: ' + Err);
    end
  else
    begin
      DoLog(ALog,'ie4uinit.exe was not found in the Windows folder.');
      Result := False;
    end;
  NotifyShell(ALog);
end;

function FullRebuild(AThumbnails: Boolean; ALog: TLogEvent): Boolean;
var
  Local,ExplorerDir: string;
  Deleted,Skipped: Integer;
  Users: TStringList;
begin
  Deleted := 0;
  Skipped := 0;
  Local := LocalAppDataDir;
  ExplorerDir := Local + 'Microsoft\Windows\Explorer\';

  Users := TStringList.Create;
  try
    if not StopExplorer(ALog) then
      DoLog(ALog,'Explorer could not be closed completely; files it still uses will be skipped.')
    else
      DoLog(ALog,'Explorer is closed.');
    try
      DoLog(ALog,'Deleting the icon cache files...');
      DeleteMatching(Local,'IconCache.db',ALog,Users,Deleted,Skipped);
      DeleteMatching(ExplorerDir,'iconcache_*.db',ALog,Users,Deleted,Skipped);
      if AThumbnails then
        begin
          DoLog(ALog,'Deleting the thumbnail cache files...');
          DeleteMatching(ExplorerDir,'thumbcache_*.db',ALog,Users,Deleted,Skipped);
        end;
      ClearSearchIcons(Local,ALog,Users,Deleted,Skipped);
      DoLog(ALog,Format('%d file(s) deleted, %d skipped.',[Deleted,Skipped]));
    finally
      // always bring the taskbar and desktop back, whatever happened above
      StartExplorer(ALog);
    end;
    NotifyShell(ALog);
    if Users.Count > 0 then
      DoLog(ALog,'These programs keep the icon cache open: ' + JoinList(Users) + '.' + sLineBreak +
        '          Close them and click Full rebuild again (Windows'' own helpers such as' + sLineBreak +
        '          Runtime Broker cannot be closed; a restart clears those).');
  finally
    Users.Free;
  end;
  Result := Skipped = 0;
end;

end.

; =============================================================================
;  Clear Icon Cache - Inno Setup 6 script
; -----------------------------------------------------------------------------
;  Installs ClearIconCache.exe in Program Files (x86) (Program Files on 32-bit
;  Windows), with a Start menu shortcut and, if ticked, a desktop shortcut.
;  The program keeps no settings or data, so nothing goes to ProgramData.
;
;  The program itself runs as the normal user (asInvoker manifest): it must,
;  because Full rebuild starts Explorer again, and an Explorer started by an
;  administrator process would run as administrator. That is why the "Launch"
;  box at the end uses runasoriginaluser.
;
;  Build
;    ..\_BuildSetup.bat (builds the program and compiles this script).
;    The version comes from ClearIconCache.exe, so nothing needs editing for a
;    new release.
;    Output: Setup\Output\ClearIconCache_Setup_<version>.exe
; =============================================================================

#define MyAppName      "Clear Icon Cache"
; the publisher: BuildManager passes its Company setting (/DCompanyName=...);
; built without it, the setup names Zero Point Technologies
#ifndef CompanyName
  #define CompanyName "Zero Point Technologies"
#endif
#define MyAppPublisher CompanyName
#define MyAppExeName   "ClearIconCache.exe"

; The project folder is the parent of this script's folder; the EXE is built there
#define MyRootDir      ExtractFileDir(RemoveBackslash(SourcePath))

#if !FileExists(MyRootDir + "\" + MyAppExeName)
  #error ClearIconCache.exe was not found - build the program first (_BuildSetup.bat).
#endif

#define MyAppVersion   GetVersionNumbersString(MyRootDir + "\" + MyAppExeName)

#if MyAppVersion == ""
  #error ClearIconCache.exe has no version information - enable it in Project Options > Version Info.
#endif

[Setup]
; NEVER change AppId: it ties upgrades and the uninstaller to earlier installs
AppId={{350AAF27-489C-49D4-85B2-1F798E0255D0}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppCopyright=Copyright (C) 2026 {#MyAppPublisher}

; Version resource of Setup.exe itself (shown in its file properties)
VersionInfoVersion={#MyAppVersion}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Setup
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

DefaultDirName={commonpf32}\{#MyAppName}
DisableDirPage=yes
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; the MIT licence in the project root (GitHub shows it there too)
LicenseFile={#MyRootDir}\LICENSE

; Program Files needs an administrator
PrivilegesRequired=admin
; One setup at a time
SetupMutex=ClearIconCacheSetup,Global\ClearIconCacheSetup

OutputDir=Output
OutputBaseFilename=ClearIconCache_Setup_{#MyAppVersion}
SetupIconFile={#MyRootDir}\ClearIconCache.ico
WizardStyle=modern
Compression=lzma2/ultra64
SolidCompression=yes

UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
; close a running copy before files are replaced or removed
CloseApplications=yes
CloseApplicationsFilter={#MyAppExeName}
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#MyRootDir}\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyRootDir}\LICENSE"; DestDir: "{app}"; DestName: "LICENCE.txt"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}";           Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{commondesktop}\{#MyAppName}";   Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; as the signed-in user, never as administrator (see the top of this script)
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/F /T /IM {#MyAppExeName}"; Flags: runhidden; RunOnceId: "KillClearIconCache"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Messages]
; the license page has no accept radios (see InitializeWizard): Next accepts
LicenseLabel3=Please read the following License Agreement. By clicking Next you accept its terms.

[Code]
procedure InitializeWizard;
begin
  // License page: the agreement and just Next (no accept / do not accept
  // choice). The accept radio is set and both radios are hidden; the text
  // takes their room.
  WizardForm.LicenseAcceptedRadio.Checked := True;
  WizardForm.LicenseAcceptedRadio.Visible := False;
  WizardForm.LicenseNotAcceptedRadio.Visible := False;
  WizardForm.LicenseMemo.Height := WizardForm.LicenseNotAcceptedRadio.Top +
    WizardForm.LicenseNotAcceptedRadio.Height - WizardForm.LicenseMemo.Top;
end;

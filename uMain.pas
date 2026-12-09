unit uMain;

{ ClearIconCache: the window. Two buttons (Quick refresh, Full rebuild), a log
  of what is being done and the result in the panel at the bottom.
  The work itself is in uIconCache. }

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Dialogs,
  Vcl.StdCtrls,
  Vcl.ExtCtrls;

type
  TfrmMain = class(TForm)
    lblIntro: TLabel;
    btnQuick: TButton;
    btnFull: TButton;
    chkThumbnails: TCheckBox;
    memLog: TMemo;
    btnClose: TButton;
    pnlStatus: TPanel;
    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure btnQuickClick(Sender: TObject);
    procedure btnFullClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
  private
    FBusy: Boolean;
    procedure Log(const AText: string);
    procedure SetBusy(ABusy: Boolean);
    procedure SetStatus(const AText: string; AColor: TColor);
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

uses
  uIconCache;

const
  C_COLOR_OK = $00C8F0C8;      // light green
  C_COLOR_WARN = $00B4E6FF;    // light orange
  C_COLOR_BUSY = $00F0E6D2;    // light blue

{ the version of this exe, e.g. '1.1.0.0' (Project Options > Version Info); '' when it has none }
function AppVersion: string;
var
  Size,Dummy: DWORD;
  Buf: TBytes;
  Info: PVSFixedFileInfo;
  Len: UINT;
begin
  Result := '';
  Size := GetFileVersionInfoSize(PChar(ParamStr(0)),Dummy);
  if Size = 0 then
    Exit;
  SetLength(Buf,Size);
  if GetFileVersionInfo(PChar(ParamStr(0)),0,Size,@Buf[0]) and
    VerQueryValue(@Buf[0],'\',Pointer(Info),Len) then
    Result := Format('%d.%d.%d.%d',[HiWord(Info.dwFileVersionMS),LoWord(Info.dwFileVersionMS),
      HiWord(Info.dwFileVersionLS),LoWord(Info.dwFileVersionLS)]);
end;

procedure TfrmMain.FormCreate(Sender: TObject);
var
  Ver: string;
begin
  // the checkbox hint is long: keep it up long enough to read
  Application.HintHidePause := 30000;
  Ver := AppVersion;
  if Ver <> '' then
    Caption := 'Clear Icon Cache ' + Ver;
  memLog.Clear;
  if Ver <> '' then
    Log('Clear Icon Cache version ' + Ver + '.');
  Log('This computer runs ' + WindowsVersionText + '.');
  Log('Quick refresh is usually enough. Use Full rebuild if an icon still looks old.');
  SetStatus('Ready.',clBtnFace);
end;

procedure TfrmMain.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  // never leave in the middle of a rebuild: Explorer might not be started again
  CanClose := not FBusy;
end;

procedure TfrmMain.Log(const AText: string);
begin
  memLog.Lines.Add(FormatDateTime('hh:nn:ss',Now) + '  ' + AText);
  memLog.Update;
end;

procedure TfrmMain.SetBusy(ABusy: Boolean);
begin
  FBusy := ABusy;
  btnQuick.Enabled := not ABusy;
  btnFull.Enabled := not ABusy;
  chkThumbnails.Enabled := not ABusy;
  btnClose.Enabled := not ABusy;
  if ABusy then
    Screen.Cursor := crHourGlass
  else
    Screen.Cursor := crDefault;
end;

procedure TfrmMain.SetStatus(const AText: string; AColor: TColor);
begin
  pnlStatus.Caption := '  ' + AText;
  pnlStatus.Color := AColor;
  pnlStatus.Update;
end;

procedure TfrmMain.btnQuickClick(Sender: TObject);
var
  Ok: Boolean;
begin
  SetBusy(True);
  try
    Log('--- Quick refresh ---');
    SetStatus('Refreshing the icon cache...',C_COLOR_BUSY);
    Ok := QuickRefresh(Log);
  finally
    SetBusy(False);
  end;
  if Ok then
    begin
      Log('Done. Icons on the desktop and taskbar may take a few seconds to update.');
      SetStatus('Done: the icon cache has been refreshed.',C_COLOR_OK);
    end
  else
    begin
      Log('The quick refresh did not fully work. Try Full rebuild.');
      SetStatus('Not fully done: try Full rebuild.',C_COLOR_WARN);
    end;
end;

procedure TfrmMain.btnFullClick(Sender: TObject);
var
  Ok: Boolean;
  Msg: string;
begin
  Msg := 'Full rebuild closes Windows Explorer for a few seconds:' + sLineBreak +
    'the taskbar, desktop icons and open folder windows will disappear and come back.' + sLineBreak +
    sLineBreak + 'Save your work in other programs first (they keep running).' + sLineBreak +
    sLineBreak + 'Close Explorer and rebuild the icon cache now?';
  if MessageDlg(Msg,mtConfirmation,[mbYes,mbNo],0) <> mrYes then
    begin
      Log('Full rebuild cancelled.');
      Exit;
    end;
  SetBusy(True);
  try
    Log('--- Full rebuild ---');
    SetStatus('Rebuilding the icon cache, please wait...',C_COLOR_BUSY);
    Ok := FullRebuild(chkThumbnails.Checked,Log);
  finally
    SetBusy(False);
  end;
  // keep this window in front after Explorer came back
  Application.BringToFront;
  if Ok then
    begin
      Log('Done. Windows builds a fresh icon cache as icons are shown.');
      SetStatus('Done: the icon cache has been rebuilt.',C_COLOR_OK);
    end
  else
    begin
      Log('Some files were in use and were left alone. Windows rebuilds them after the next restart.');
      SetStatus('Mostly done: some files were in use (see the list above).',C_COLOR_WARN);
    end;
end;

procedure TfrmMain.btnCloseClick(Sender: TObject);
begin
  Close;
end;

end.

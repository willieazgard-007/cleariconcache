program ClearIconCache;

{ Clear Icon Cache: refreshes the Windows 10/11 icon cache without a reboot,
  so a changed program icon shows on the desktop shortcut and taskbar.
  Runs as the normal user (manifest asInvoker in Resources.rc).  Delphi XE3 }

uses
  Vcl.Forms,
  uIconCache in 'uIconCache.pas',
  uMain in 'uMain.pas' {frmMain};

{$R *.res}
{$R 'Resources.res' 'Resources.rc'}

begin
  Application.Initialize;
  Application.Title := 'Clear Icon Cache';
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.

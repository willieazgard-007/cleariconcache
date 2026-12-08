object frmMain: TfrmMain
  Left = 0
  Top = 0
  BorderIcons = [biSystemMenu, biMinimize]
  BorderStyle = bsSingle
  Caption = 'Clear Icon Cache'
  ClientHeight = 440
  ClientWidth = 600
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -13
  Font.Name = 'Verdana'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 16
  object lblIntro: TLabel
    Left = 12
    Top = 10
    Width = 576
    Height = 48
    AutoSize = False
    Caption =
      'Makes Windows show changed program icons (desktop shortcuts, tas' +
      'kbar, Start menu) without restarting the computer.'
    WordWrap = True
  end
  object btnQuick: TButton
    Left = 12
    Top = 62
    Width = 180
    Height = 32
    Caption = 'Quick refresh'
    Default = True
    TabOrder = 0
    OnClick = btnQuickClick
  end
  object btnFull: TButton
    Left = 202
    Top = 62
    Width = 180
    Height = 32
    Caption = 'Full rebuild...'
    TabOrder = 1
    OnClick = btnFullClick
  end
  object chkThumbnails: TCheckBox
    Left = 12
    Top = 104
    Width = 576
    Height = 20
    Hint =
      'Only used by Full rebuild (Quick refresh ignores it).'#13#10#13#10'Not t' +
      'icked: only program icons are cleared (desktop shortcuts,'#13#10'taskbar' +
      ', Start menu). Your photo previews stay as they are.'#13#10#13#10'Ticked: ' +
      'photo, video and PDF previews in File Explorer are'#13#10'cleared too. W' +
      'indows makes new ones when you open those'#13#10'folders, so they may sh' +
      'ow blank for a moment the first time.'#13#10#13#10'Tick it only when a pi' +
      'cture shows the wrong preview.'#13#10'For a program icon, leave it untic' +
      'ked.'
    Caption = 'Full rebuild: also delete the thumbnail cache (picture previews)'
    ParentShowHint = False
    ShowHint = True
    TabOrder = 2
  end
  object memLog: TMemo
    Left = 12
    Top = 132
    Width = 576
    Height = 230
    Color = clWhite
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 3
  end
  object btnClose: TButton
    Left = 488
    Top = 372
    Width = 100
    Height = 30
    Cancel = True
    Caption = 'Close'
    TabOrder = 4
    OnClick = btnCloseClick
  end
  object pnlStatus: TPanel
    AlignWithMargins = True
    Left = 3
    Top = 409
    Width = 594
    Height = 28
    Align = alBottom
    Alignment = taLeftJustify
    BevelInner = bvLowered
    Caption = '  Ready.'
    Color = cl3DLight
    ParentBackground = False
    TabOrder = 5
  end
end

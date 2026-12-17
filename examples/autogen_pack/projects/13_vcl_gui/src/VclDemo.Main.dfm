object frmVclDemo: TfrmVclDemo
  Left = 0
  Top = 0
  Caption = 'pascal_make autogen demo 13 - VCL'
  ClientHeight = 240
  ClientWidth = 460
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  OnCreate = FormCreate
  Position = poScreenCenter
  TextHeight = 21
  object lblInfo: TLabel
    Left = 20
    Top = 24
    Width = 400
    Height = 21
    Caption = 'press the button, or start with --auto'
  end
  object btnPing: TButton
    Left = 20
    Top = 64
    Width = 150
    Height = 38
    Caption = 'Ping'
    TabOrder = 0
    OnClick = btnPingClick
  end
  object tmrAuto: TTimer
    Enabled = False
    Interval = 350
    OnTimer = tmrAutoTimer
    Left = 20
    Top = 140
  end
end

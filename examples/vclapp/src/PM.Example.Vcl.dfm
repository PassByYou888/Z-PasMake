object frmVcl: TfrmVcl
  Left = 0
  Top = 0
  Caption = 'pascal_make example - VCL'
  ClientHeight = 200
  ClientWidth = 430
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  TextHeight = 21
  object lblInfo: TLabel
    Left = 20
    Top = 24
    Width = 320
    Height = 21
    Caption = 'this window comes from a .dfm file'
  end
  object btnPing: TButton
    Left = 20
    Top = 64
    Width = 120
    Height = 34
    Caption = 'Ping'
    TabOrder = 0
    OnClick = btnPingClick
  end
end
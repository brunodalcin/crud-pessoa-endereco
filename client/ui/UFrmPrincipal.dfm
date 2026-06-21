object FrmPrincipal: TFrmPrincipal
  Left = 0
  Top = 0
  Caption = 'Menu Principal'
  ClientHeight = 340
  ClientWidth = 560
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  TextHeight = 15
  object pnlConteudo: TPanel
    Left = 0
    Top = 0
    Width = 560
    Height = 340
    Align = alClient
    BevelOuter = bvNone
    Padding.Left = 32
    Padding.Top = 32
    Padding.Right = 32
    Padding.Bottom = 32
    TabOrder = 0
    object lblTitulo: TLabel
      Left = 32
      Top = 32
      Width = 271
      Height = 32
      Caption = 'CRUD Pessoa e Endere'#231'o'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -24
      Font.Name = 'Segoe UI Semibold'
      Font.Style = []
      ParentFont = False
    end
    object lblSubtitulo: TLabel
      Left = 32
      Top = 76
      Width = 338
      Height = 15
      Caption = 'Cliente desktop para cadastro, navegacao e importa'#231#227'o em lote.'
    end
    object btnCadastroPessoa: TButton
      Left = 32
      Top = 136
      Width = 220
      Height = 44
      Caption = 'Cadastro de Pessoas'
      TabOrder = 0
      OnClick = btnCadastroPessoaClick
    end
    object btnSair: TButton
      Left = 32
      Top = 196
      Width = 220
      Height = 44
      Caption = 'Sair'
      TabOrder = 1
      OnClick = btnSairClick
    end
  end
end

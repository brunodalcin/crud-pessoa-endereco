object FrmImportacaoLote: TFrmImportacaoLote
  Left = 0
  Top = 0
  Caption = 'Inser'#231#227'o de Clientes em Lote'
  ClientHeight = 500
  ClientWidth = 760
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnCreate = FormCreate
  TextHeight = 15
  object pnlConteudo: TPanel
    Left = 0
    Top = 0
    Width = 760
    Height = 445
    Align = alClient
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 12
    Padding.Right = 12
    Padding.Bottom = 12
    TabOrder = 0
    object lblInstrucoes: TLabel
      Left = 12
      Top = 12
      Width = 482
      Height = 15
      Caption = 
        'Cada linha deve seguir o formato: natureza;documento;primeiro_no' +
        'me;segundo_nome;cep'
    end
    object lblStatus: TLabel
      Left = 12
      Top = 418
      Width = 32
      Height = 15
      Caption = 'Status'
    end
    object memRegistros: TMemo
      Left = 12
      Top = 40
      Width = 736
      Height = 333
      Align = alCustom
      ScrollBars = ssVertical
      TabOrder = 0
    end
    object pbImportacao: TProgressBar
      Left = 12
      Top = 390
      Width = 736
      Height = 20
      TabOrder = 1
    end
  end
  object pnlAcoes: TPanel
    Left = 0
    Top = 445
    Width = 760
    Height = 55
    Align = alBottom
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 10
    Padding.Right = 12
    Padding.Bottom = 10
    TabOrder = 1
    object btnCarregarExemplo: TButton
      Left = 12
      Top = 10
      Width = 135
      Height = 35
      Caption = 'Carregar Exemplo'
      TabOrder = 0
      OnClick = btnCarregarExemploClick
    end
    object btnCarregarArquivo: TButton
      Left = 153
      Top = 10
      Width = 135
      Height = 35
      Caption = 'Carregar Arquivo'
      TabOrder = 1
      OnClick = btnCarregarArquivoClick
    end
    object btnImportar: TButton
      Left = 294
      Top = 10
      Width = 110
      Height = 35
      Caption = 'Importar'
      TabOrder = 2
      OnClick = btnImportarClick
    end
    object btnFechar: TButton
      Left = 658
      Top = 10
      Width = 90
      Height = 35
      Caption = 'Fechar'
      TabOrder = 3
      OnClick = btnFecharClick
    end
  end
  object dlgAbrirArquivo: TOpenDialog
    Left = 688
    Top = 16
  end
end

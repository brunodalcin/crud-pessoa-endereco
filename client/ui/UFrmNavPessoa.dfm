object FrmNavPessoa: TFrmNavPessoa
  Left = 0
  Top = 0
  Caption = 'Cadastro de Pessoas - Lista'
  ClientHeight = 680
  ClientWidth = 1180
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnCreate = FormCreate
  TextHeight = 15
  object pnlFiltros: TPanel
    Left = 0
    Top = 0
    Width = 1180
    Height = 160
    Align = alTop
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 12
    Padding.Right = 12
    Padding.Bottom = 8
    TabOrder = 0
    object lblFiltroNatureza: TLabel
      Left = 12
      Top = 12
      Width = 47
      Height = 15
      Caption = 'Natureza'
    end
    object lblFiltroDocumento: TLabel
      Left = 152
      Top = 12
      Width = 63
      Height = 15
      Caption = 'Documento'
    end
    object lblFiltroPrimeiroNome: TLabel
      Left = 320
      Top = 12
      Width = 79
      Height = 15
      Caption = 'Primeiro nome'
    end
    object lblFiltroSegundoNome: TLabel
      Left = 520
      Top = 12
      Width = 81
      Height = 15
      Caption = 'Segundo nome'
    end
    object lblFiltroCep: TLabel
      Left = 720
      Top = 12
      Width = 21
      Height = 15
      Caption = 'CEP'
    end
    object lblFiltroUf: TLabel
      Left = 844
      Top = 12
      Width = 14
      Height = 15
      Caption = 'UF'
    end
    object lblFiltroCidade: TLabel
      Left = 912
      Top = 12
      Width = 37
      Height = 15
      Caption = 'Cidade'
    end
    object lblFiltroBairro: TLabel
      Left = 12
      Top = 72
      Width = 31
      Height = 15
      Caption = 'Bairro'
    end
    object lblStatusIntegracao: TLabel
      Left = 212
      Top = 72
      Width = 91
      Height = 15
      Caption = 'Status integracao'
    end
    object cmbFiltroNatureza: TComboBox
      Left = 12
      Top = 33
      Width = 121
      Height = 23
      Style = csDropDownList
      ItemIndex = 0
      TabOrder = 0
      Text = 'Todos'
      OnChange = OnChangeFiltrar
      Items.Strings = (
        'Todos'
        'Fisica'
        'Juridica')
    end
    object edtFiltroDocumento: TEdit
      Left = 152
      Top = 33
      Width = 145
      Height = 23
      TabOrder = 1
      OnChange = OnChangeFiltrar
    end
    object edtFiltroPrimeiroNome: TEdit
      Left = 320
      Top = 33
      Width = 177
      Height = 23
      TabOrder = 2
      OnChange = OnChangeFiltrar
    end
    object edtFiltroSegundoNome: TEdit
      Left = 520
      Top = 33
      Width = 177
      Height = 23
      TabOrder = 3
      OnChange = OnChangeFiltrar
    end
    object edtFiltroCep: TEdit
      Left = 720
      Top = 33
      Width = 105
      Height = 23
      TabOrder = 4
      OnChange = OnChangeFiltrar
    end
    object edtFiltroUf: TEdit
      Left = 844
      Top = 33
      Width = 49
      Height = 23
      CharCase = ecUpperCase
      TabOrder = 5
      OnChange = OnChangeFiltrar
    end
    object edtFiltroCidade: TEdit
      Left = 912
      Top = 33
      Width = 177
      Height = 23
      TabOrder = 6
      OnChange = OnChangeFiltrar
    end
    object edtFiltroBairro: TEdit
      Left = 12
      Top = 93
      Width = 177
      Height = 23
      TabOrder = 7
      OnChange = OnChangeFiltrar
    end
    object cmbStatusIntegracao: TComboBox
      Left = 212
      Top = 93
      Width = 145
      Height = 23
      Style = csDropDownList
      ItemIndex = 0
      TabOrder = 8
      Text = 'Todos'
      OnChange = OnChangeFiltrar
      Items.Strings = (
        'Todos'
        'Pendente'
        'Integrado')
    end
  end
  object pnlAcoes: TPanel
    Left = 0
    Top = 160
    Width = 1180
    Height = 55
    Align = alTop
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 10
    Padding.Right = 12
    Padding.Bottom = 10
    TabOrder = 1
    object btnLimparFiltros: TButton
      Left = 12
      Top = 14
      Width = 110
      Height = 35
      Caption = 'Limpar Filtros'
      TabOrder = 0
      OnClick = btnLimparFiltrosClick
    end
    object btnNovo: TButton
      Left = 128
      Top = 14
      Width = 90
      Height = 35
      Caption = 'Novo'
      TabOrder = 1
      OnClick = btnNovoClick
    end
    object btnEditar: TButton
      Left = 224
      Top = 14
      Width = 90
      Height = 35
      Caption = 'Editar'
      TabOrder = 2
      OnClick = btnEditarClick
    end
    object btnExcluir: TButton
      Left = 320
      Top = 14
      Width = 90
      Height = 35
      Caption = 'Excluir'
      TabOrder = 3
      OnClick = btnExcluirClick
    end
    object btnAtualizarCepPendentes: TButton
      Left = 501
      Top = 14
      Width = 145
      Height = 35
      Caption = 'Atualizar CEP Pendentes'
      TabOrder = 4
      OnClick = btnAtualizarCepPendentesClick
    end
    object btnInserirLote: TButton
      Left = 652
      Top = 14
      Width = 145
      Height = 35
      Caption = 'Inserir Clientes em Lote'
      TabOrder = 5
      OnClick = btnInserirLoteClick
    end
    object btnFechar: TButton
      Left = 999
      Top = 14
      Width = 90
      Height = 35
      Caption = 'Fechar'
      TabOrder = 6
      OnClick = btnFecharClick
    end
  end
  object dbgPessoas: TDBGrid
    Left = 0
    Top = 215
    Width = 1180
    Height = 465
    Align = alClient
    Options = [dgTitles, dgIndicator, dgColumnResize, dgColLines, dgRowLines, dgTabs, dgRowSelect, dgConfirmDelete, dgCancelOnExit]
    TabOrder = 2
    TitleFont.Charset = DEFAULT_CHARSET
    TitleFont.Color = clWindowText
    TitleFont.Height = -12
    TitleFont.Name = 'Segoe UI'
    TitleFont.Style = []
    OnDblClick = dbgPessoasDblClick
  end
  object TTimerFiltro: TTimer
    Enabled = False
    Interval = 400
    OnTimer = TTimerFiltroTimer
    Left = 424
    Top = 80
  end
end

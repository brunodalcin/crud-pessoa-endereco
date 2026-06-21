object FrmCadPessoa: TFrmCadPessoa
  Left = 0
  Top = 0
  Caption = 'Cadastro de Pessoa'
  ClientHeight = 640
  ClientWidth = 900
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
    Width = 900
    Height = 585
    Align = alClient
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 12
    Padding.Right = 12
    Padding.Bottom = 12
    TabOrder = 0
    object gpId: TGroupBox
      Left = 12
      Top = 12
      Width = 876
      Height = 73
      Align = alTop
      Caption = 'Identificacao'
      TabOrder = 0
      object lblIdPessoa: TLabel
        Left = 16
        Top = 31
        Width = 49
        Height = 15
        Caption = 'Id Pessoa'
      end
      object lblDtRegistro: TLabel
        Left = 184
        Top = 31
        Width = 67
        Height = 15
        Caption = 'Data registro'
      end
      object edtIdPessoa: TEdit
        Left = 73
        Top = 28
        Width = 89
        Height = 23
        ReadOnly = True
        TabOrder = 0
      end
      object dtpDtRegistro: TDateTimePicker
        Left = 258
        Top = 28
        Width = 121
        Height = 23
        Date = 46192.000000000000000000
        Time = 46192.000000000000000000
        TabOrder = 1
      end
    end
    object gpPessoa: TGroupBox
      Left = 12
      Top = 85
      Width = 876
      Height = 168
      Align = alTop
      Caption = 'Dados da Pessoa'
      TabOrder = 1
      object lblNatureza: TLabel
        Left = 16
        Top = 33
        Width = 47
        Height = 15
        Caption = 'Natureza'
      end
      object lblDocumento: TLabel
        Left = 248
        Top = 33
        Width = 63
        Height = 15
        Caption = 'Documento'
      end
      object lblPrimeiroNome: TLabel
        Left = 16
        Top = 91
        Width = 79
        Height = 15
        Caption = 'Primeiro nome'
      end
      object lblSegundoNome: TLabel
        Left = 447
        Top = 91
        Width = 81
        Height = 15
        Caption = 'Segundo nome'
      end
      object cmbNatureza: TComboBox
        Left = 16
        Top = 54
        Width = 209
        Height = 23
        Style = csDropDownList
        ItemIndex = 0
        TabOrder = 0
        Text = '0 - Fisica'
        Items.Strings = (
          '0 - Fisica'
          '1 - Juridica')
      end
      object edtDocumento: TEdit
        Left = 248
        Top = 54
        Width = 209
        Height = 23
        MaxLength = 20
        TabOrder = 1
      end
      object edtPrimeiroNome: TEdit
        Left = 16
        Top = 112
        Width = 409
        Height = 23
        MaxLength = 100
        TabOrder = 2
      end
      object edtSegundoNome: TEdit
        Left = 447
        Top = 112
        Width = 409
        Height = 23
        MaxLength = 100
        TabOrder = 3
      end
    end
    object gpEndereco: TGroupBox
      Left = 12
      Top = 253
      Width = 876
      Height = 96
      Align = alTop
      Caption = 'Dados do Endere'#231'o'
      TabOrder = 2
      object lblIdEndereco: TLabel
        Left = 16
        Top = 39
        Width = 62
        Height = 15
        Caption = 'Id Endere'#231'o'
      end
      object lblCep: TLabel
        Left = 184
        Top = 39
        Width = 21
        Height = 15
        Caption = 'CEP'
      end
      object edtIdEndereco: TEdit
        Left = 16
        Top = 60
        Width = 145
        Height = 23
        ReadOnly = True
        TabOrder = 0
      end
      object edtCep: TEdit
        Left = 184
        Top = 60
        Width = 145
        Height = 23
        MaxLength = 15
        TabOrder = 1
      end
    end
    object gpIntegracaoCep: TGroupBox
      Left = 12
      Top = 349
      Width = 876
      Height = 224
      Align = alClient
      Caption = 'Dados Integrados do CEP'
      TabOrder = 3
      object lblUf: TLabel
        Left = 16
        Top = 33
        Width = 14
        Height = 15
        Caption = 'UF'
      end
      object lblCidade: TLabel
        Left = 112
        Top = 33
        Width = 37
        Height = 15
        Caption = 'Cidade'
      end
      object lblBairro: TLabel
        Left = 520
        Top = 33
        Width = 31
        Height = 15
        Caption = 'Bairro'
      end
      object lblLogradouro: TLabel
        Left = 16
        Top = 91
        Width = 62
        Height = 15
        Caption = 'Logradouro'
      end
      object lblComplemento: TLabel
        Left = 520
        Top = 91
        Width = 77
        Height = 15
        Caption = 'Complemento'
      end
      object edtUf: TEdit
        Left = 16
        Top = 54
        Width = 73
        Height = 23
        Color = clInfoBk
        Enabled = False
        ReadOnly = True
        TabOrder = 0
      end
      object edtCidade: TEdit
        Left = 112
        Top = 54
        Width = 385
        Height = 23
        Color = clInfoBk
        Enabled = False
        ReadOnly = True
        TabOrder = 1
      end
      object edtBairro: TEdit
        Left = 520
        Top = 54
        Width = 336
        Height = 23
        Color = clInfoBk
        Enabled = False
        ReadOnly = True
        TabOrder = 2
      end
      object edtLogradouro: TEdit
        Left = 16
        Top = 112
        Width = 481
        Height = 23
        Color = clInfoBk
        Enabled = False
        ReadOnly = True
        TabOrder = 3
      end
      object edtComplemento: TEdit
        Left = 520
        Top = 112
        Width = 336
        Height = 23
        Color = clInfoBk
        Enabled = False
        ReadOnly = True
        TabOrder = 4
      end
    end
  end
  object pnlAcoes: TPanel
    Left = 0
    Top = 585
    Width = 900
    Height = 55
    Align = alBottom
    BevelOuter = bvNone
    Padding.Left = 12
    Padding.Top = 10
    Padding.Right = 12
    Padding.Bottom = 10
    TabOrder = 1
    object btnNovo: TButton
      Left = 12
      Top = 10
      Width = 90
      Height = 35
      Caption = 'Novo'
      TabOrder = 0
      OnClick = btnNovoClick
    end
    object btnSalvar: TButton
      Left = 108
      Top = 10
      Width = 90
      Height = 35
      Caption = 'Salvar'
      TabOrder = 1
      OnClick = btnSalvarClick
    end
    object btnExcluir: TButton
      Left = 204
      Top = 10
      Width = 90
      Height = 35
      Caption = 'Excluir'
      TabOrder = 2
      OnClick = btnExcluirClick
    end
    object btnFechar: TButton
      Left = 798
      Top = 10
      Width = 90
      Height = 35
      Caption = 'Fechar'
      TabOrder = 3
      OnClick = btnFecharClick
    end
  end
end

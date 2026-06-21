unit UFrmCadPessoa;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.ComCtrls, Client.PessoaService, Client.CepService, PessoaCadastroDTO;

type
  TFrmCadPessoa = class(TForm)
    pnlConteudo: TPanel;
    gpId: TGroupBox;
    lblIdPessoa: TLabel;
    edtIdPessoa: TEdit;
    lblDtRegistro: TLabel;
    dtpDtRegistro: TDateTimePicker;
    gpPessoa: TGroupBox;
    lblNatureza: TLabel;
    cmbNatureza: TComboBox;
    lblDocumento: TLabel;
    edtDocumento: TEdit;
    lblPrimeiroNome: TLabel;
    edtPrimeiroNome: TEdit;
    lblSegundoNome: TLabel;
    edtSegundoNome: TEdit;
    gpEndereco: TGroupBox;
    lblIdEndereco: TLabel;
    edtIdEndereco: TEdit;
    lblCep: TLabel;
    edtCep: TEdit;
    gpIntegracaoCep: TGroupBox;
    lblUf: TLabel;
    edtUf: TEdit;
    lblCidade: TLabel;
    edtCidade: TEdit;
    lblBairro: TLabel;
    edtBairro: TEdit;
    lblLogradouro: TLabel;
    edtLogradouro: TEdit;
    lblComplemento: TLabel;
    edtComplemento: TEdit;
    pnlAcoes: TPanel;
    btnNovo: TButton;
    btnSalvar: TButton;
    btnExcluir: TButton;
    btnFechar: TButton;
    procedure FormCreate(Sender: TObject);
    procedure btnNovoClick(Sender: TObject);
    procedure btnSalvarClick(Sender: TObject);
    procedure btnExcluirClick(Sender: TObject);
    procedure btnFecharClick(Sender: TObject);
  private
    FPessoaService: IClientPessoaService;
    FCepService: IClientCepService;
    procedure AtualizarEstadoBotoes;
    function ValidarTela: Boolean;
    procedure ClearForm;
    procedure FromDTO(const APessoa: TPessoaCadastroDTO);
    function ToDTO: TPessoaCadastroDTO;
  public
    procedure ConfigurarNovo;
    procedure CarregarPessoa(const AIdPessoa: Int64);
  end;

var
  FrmCadPessoa: TFrmCadPessoa;

implementation

uses
  EnderecoIntegracaoDTO;

{$R *.dfm}

procedure TFrmCadPessoa.AtualizarEstadoBotoes;
var
  LPossuiId: Boolean;
begin
  LPossuiId := Trim(edtIdPessoa.Text) <> '';
  btnExcluir.Enabled := LPossuiId;
end;

procedure TFrmCadPessoa.btnExcluirClick(Sender: TObject);
begin
  if Trim(edtIdPessoa.Text) = '' then
    Exit;

  if MessageDlg('Confirma a exclusao da pessoa e do endereco associado?', mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;

  FPessoaService.Excluir(StrToInt64Def(edtIdPessoa.Text, 0));
  ModalResult := mrOk;
end;

procedure TFrmCadPessoa.btnFecharClick(Sender: TObject);
begin
  Close;
end;

procedure TFrmCadPessoa.btnNovoClick(Sender: TObject);
begin
  ConfigurarNovo;
end;

procedure TFrmCadPessoa.btnSalvarClick(Sender: TObject);
var
  LPessoa: TPessoaCadastroDTO;
  LPessoaSalva: TPessoaCadastroDTO;
begin
  if not ValidarTela then
    Exit;

  LPessoa := ToDTO;
  try
    LPessoaSalva := FPessoaService.Salvar(LPessoa);
    try
      FromDTO(LPessoaSalva);
      AtualizarEstadoBotoes;
      ModalResult := mrOk;
    finally
      LPessoaSalva.Free;
    end;
  finally
    LPessoa.Free;
  end;
end;

procedure TFrmCadPessoa.CarregarPessoa(const AIdPessoa: Int64);
var
  LPessoa: TPessoaCadastroDTO;
begin
  LPessoa := FPessoaService.ObterPorId(AIdPessoa);
  try
    FromDTO(LPessoa);
  finally
    LPessoa.Free;
  end;

  AtualizarEstadoBotoes;
end;

procedure TFrmCadPessoa.ConfigurarNovo;
begin
  ClearForm;
  AtualizarEstadoBotoes;
end;

procedure TFrmCadPessoa.FormCreate(Sender: TObject);
begin
  FPessoaService := TPessoaServices.Current;
  FCepService := TCepServices.Current;
  ConfigurarNovo;
end;

procedure TFrmCadPessoa.ClearForm;
begin
  edtIdPessoa.Clear;
  edtIdEndereco.Clear;
  cmbNatureza.ItemIndex := 0;
  edtDocumento.Clear;
  edtPrimeiroNome.Clear;
  edtSegundoNome.Clear;
  edtCep.Clear;
  edtUf.Clear;
  edtCidade.Clear;
  edtBairro.Clear;
  edtLogradouro.Clear;
  edtComplemento.Clear;
  dtpDtRegistro.Date := Date;
end;

procedure TFrmCadPessoa.FromDTO(const APessoa: TPessoaCadastroDTO);
begin
  if APessoa = nil then
  begin
    ClearForm;
    Exit;
  end;

  edtIdPessoa.Text := APessoa.IdPessoa.ToString;
  edtIdEndereco.Text := APessoa.Endereco.IdEndereco.ToString;
  cmbNatureza.ItemIndex := APessoa.FlNatureza;
  edtDocumento.Text := APessoa.DsDocumento;
  edtPrimeiroNome.Text := APessoa.NmPrimeiro;
  edtSegundoNome.Text := APessoa.NmSegundo;
  if APessoa.DtRegistro > 0 then
    dtpDtRegistro.Date := APessoa.DtRegistro
  else
    dtpDtRegistro.Date := Date;
  edtCep.Text := APessoa.Endereco.DsCep;
  edtUf.Text := APessoa.EnderecoIntegracao.DsUf;
  edtCidade.Text := APessoa.EnderecoIntegracao.NmCidade;
  edtBairro.Text := APessoa.EnderecoIntegracao.NmBairro;
  edtLogradouro.Text := APessoa.EnderecoIntegracao.NmLogradouro;
  edtComplemento.Text := APessoa.EnderecoIntegracao.DsComplemento;
end;

function TFrmCadPessoa.ToDTO: TPessoaCadastroDTO;
begin
  Result := TPessoaCadastroDTO.Create;
  Result.IdPessoa := StrToInt64Def(Trim(edtIdPessoa.Text), 0);
  Result.FlNatureza := cmbNatureza.ItemIndex;
  Result.DsDocumento := Trim(edtDocumento.Text);
  Result.NmPrimeiro := Trim(edtPrimeiroNome.Text);
  Result.NmSegundo := Trim(edtSegundoNome.Text);
  Result.DtRegistro := dtpDtRegistro.Date;
  Result.Endereco.IdEndereco := StrToInt64Def(Trim(edtIdEndereco.Text), 0);
  Result.Endereco.IdPessoa := Result.IdPessoa;
  Result.Endereco.DsCep := Trim(edtCep.Text);
  Result.EnderecoIntegracao.DsUf := Trim(edtUf.Text);
  Result.EnderecoIntegracao.NmCidade := Trim(edtCidade.Text);
  Result.EnderecoIntegracao.NmBairro := Trim(edtBairro.Text);
  Result.EnderecoIntegracao.NmLogradouro := Trim(edtLogradouro.Text);
  Result.EnderecoIntegracao.DsComplemento := Trim(edtComplemento.Text);
end;

function TFrmCadPessoa.ValidarTela: Boolean;
begin
  Result := False;

  if cmbNatureza.ItemIndex < 0 then
    raise Exception.Create('Natureza obrigatoria.');
  if Trim(edtDocumento.Text) = '' then
    raise Exception.Create('Documento obrigatorio.');
  if Trim(edtPrimeiroNome.Text) = '' then
    raise Exception.Create('Primeiro nome obrigatorio.');
  if Trim(edtSegundoNome.Text) = '' then
    raise Exception.Create('Segundo nome obrigatorio.');
  if Trim(edtCep.Text) = '' then
    raise Exception.Create('CEP obrigatorio.');

  Result := True;
end;

end.

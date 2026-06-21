unit UFrmNavPessoa;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.DBGrids,
  Data.DB, FireDAC.Comp.Client, Client.PessoaService, Client.CepService,
  PessoaFiltroDTO, PessoaConsultaDTO, CepAtualizacaoResumoDTO,
  System.Generics.Collections, Vcl.Grids;

type
  TFrmNavPessoa = class(TForm)
    pnlFiltros: TPanel;
    lblFiltroNatureza: TLabel;
    cmbFiltroNatureza: TComboBox;
    lblFiltroDocumento: TLabel;
    edtFiltroDocumento: TEdit;
    lblFiltroPrimeiroNome: TLabel;
    edtFiltroPrimeiroNome: TEdit;
    lblFiltroSegundoNome: TLabel;
    edtFiltroSegundoNome: TEdit;
    lblFiltroCep: TLabel;
    edtFiltroCep: TEdit;
    lblFiltroUf: TLabel;
    edtFiltroUf: TEdit;
    lblFiltroCidade: TLabel;
    edtFiltroCidade: TEdit;
    lblFiltroBairro: TLabel;
    edtFiltroBairro: TEdit;
    lblStatusIntegracao: TLabel;
    cmbStatusIntegracao: TComboBox;
    pnlAcoes: TPanel;
    btnLimparFiltros: TButton;
    btnNovo: TButton;
    btnEditar: TButton;
    btnExcluir: TButton;
    btnAtualizarCepPendentes: TButton;
    btnInserirLote: TButton;
    btnFechar: TButton;
    dbgPessoas: TDBGrid;
    TTimerFiltro: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure btnLimparFiltrosClick(Sender: TObject);
    procedure btnNovoClick(Sender: TObject);
    procedure btnEditarClick(Sender: TObject);
    procedure btnExcluirClick(Sender: TObject);
    procedure btnAtualizarCepPendentesClick(Sender: TObject);
    procedure btnInserirLoteClick(Sender: TObject);
    procedure btnFecharClick(Sender: TObject);
    procedure dbgPessoasDblClick(Sender: TObject);
    procedure OnChangeFiltrar(Sender: TObject);
    procedure TTimerFiltroTimer(Sender: TObject);
  private
    FPessoaService: IClientPessoaService;
    FCepService: IClientCepService;
    FMemTable: TFDMemTable;
    FDataSource: TDataSource;
    FAtualizandoGrid: Boolean;
    function CriarFiltro: TPessoaFiltroDTO;
    function GetPessoaSelecionadaId: Int64;
    procedure AtualizarGrid;
    procedure AbrirCadastro(const AIdPessoa: Int64 = 0);
    procedure ConfigurarColunasGrid;
    procedure ConfigurarMemTable;
    procedure CarregarPessoasNoGrid(const APessoas: TObjectList<TPessoaConsultaDTO>);
  public
  end;

var
  FrmNavPessoa: TFrmNavPessoa;

implementation

uses
  UFrmCadPessoa,
  UFrmImportacaoLote,
  System.Threading,
  System.StrUtils;

{$R *.dfm}

procedure TFrmNavPessoa.AbrirCadastro(const AIdPessoa: Int64);
begin
  with TFrmCadPessoa.Create(Self) do
    try
      if AIdPessoa > 0 then
        CarregarPessoa(AIdPessoa)
      else
        ConfigurarNovo;

      if ShowModal = mrOk then
        AtualizarGrid;
    finally
      Free;
    end;
end;

procedure TFrmNavPessoa.ConfigurarColunasGrid;

  procedure AddColumn(const AFieldName, ATitle: string; const AWidth: Integer);
  var
    LColumn: TColumn;
  begin
    LColumn := dbgPessoas.Columns.Add;
    LColumn.FieldName := AFieldName;
    LColumn.Title.Caption := ATitle;
    LColumn.Width := AWidth;
  end;

begin
  dbgPessoas.Columns.BeginUpdate;
  try
    dbgPessoas.Columns.Clear;
    AddColumn('IdPessoa', 'Id Pessoa', 70);
    AddColumn('FlNatureza', 'Natureza', 70);
    AddColumn('DsDocumento', 'Documento', 120);
    AddColumn('NmPrimeiro', 'Primeiro Nome', 140);
    AddColumn('NmSegundo', 'Segundo Nome', 140);
    AddColumn('DtRegistro', 'Data Registro', 90);
    AddColumn('DsCep', 'CEP', 90);
    AddColumn('DsUf', 'UF', 40);
    AddColumn('NmCidade', 'Cidade', 120);
    AddColumn('NmBairro', 'Bairro', 120);
    AddColumn('NmLogradouro', 'Logradouro', 150);
    AddColumn('DsComplemento', 'Complemento', 120);
    AddColumn('StatusIntegracao', 'Status Integracao', 110);
  finally
    dbgPessoas.Columns.EndUpdate;
  end;
end;

procedure TFrmNavPessoa.AtualizarGrid;
var
  LFiltro: TPessoaFiltroDTO;
  LPessoas: TObjectList<TPessoaConsultaDTO>;
begin
  if FAtualizandoGrid then
    Exit;

  FAtualizandoGrid := True;
  LPessoas := nil;
  LFiltro := CriarFiltro;
  try
    try
      LPessoas := FPessoaService.Listar(LFiltro);
      try
        CarregarPessoasNoGrid(LPessoas);
      finally
        LPessoas.Free;
      end;
    finally
      FAtualizandoGrid := False;
    end;
  finally
    LFiltro.Free;
  end;
end;

procedure TFrmNavPessoa.btnAtualizarCepPendentesClick(Sender: TObject);
var
  LResumo: TCepAtualizacaoResumoDTO;
begin
  if MessageDlg('Deseja atualizar os endereços com CEP pendentes?', mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;

  btnAtualizarCepPendentes.Enabled := False;
  Caption := 'Cadastro de Pessoas - Lista (Atualizando CEPs...)';
  TTask.Run(
    procedure
    var
      LErro: string;
    begin
      LErro := '';
      LResumo := nil;
      try
        LResumo := FCepService.AtualizarPendentes;
      except
        on E: Exception do
          LErro := E.Message;
      end;

      TThread.Queue(nil,
        procedure
        begin
          btnAtualizarCepPendentes.Enabled := True;
          Caption := 'Cadastro de Pessoas - Lista';
          if LErro <> '' then
            ShowMessage(LErro)
          else
          begin
            ShowMessage(Format(
              'Atualizacao concluida.' + sLineBreak +
              'Total: %d' + sLineBreak +
              'Processados: %d' + sLineBreak +
              'Atualizados: %d' + sLineBreak +
              'Falhas: %d' + sLineBreak +
              'Mensagem: %s',
              [LResumo.Total, LResumo.Processados, LResumo.Atualizados, LResumo.Falhas,
               IfThen(Trim(LResumo.Mensagem) <> '', LResumo.Mensagem, 'Sem falhas registradas.')]));
            AtualizarGrid;
          end;
          LResumo.Free;
        end);
    end);
end;

procedure TFrmNavPessoa.CarregarPessoasNoGrid(
  const APessoas: TObjectList<TPessoaConsultaDTO>);
var
  LPessoa: TPessoaConsultaDTO;
begin
  ConfigurarMemTable;
  FMemTable.DisableControls;
  try
    FMemTable.EmptyDataSet;
    if APessoas = nil then
      Exit;

    for LPessoa in APessoas do
    begin
      FMemTable.Append;
      FMemTable.FieldByName('IdPessoa').AsLargeInt := LPessoa.IdPessoa;
      FMemTable.FieldByName('FlNatureza').AsInteger := LPessoa.FlNatureza;
      FMemTable.FieldByName('DsDocumento').AsString := LPessoa.DsDocumento;
      FMemTable.FieldByName('NmPrimeiro').AsString := LPessoa.NmPrimeiro;
      FMemTable.FieldByName('NmSegundo').AsString := LPessoa.NmSegundo;
      FMemTable.FieldByName('DtRegistro').AsDateTime := LPessoa.DtRegistro;
      FMemTable.FieldByName('IdEndereco').AsLargeInt := LPessoa.IdEndereco;
      FMemTable.FieldByName('DsCep').AsString := LPessoa.DsCep;
      FMemTable.FieldByName('DsUf').AsString := LPessoa.DsUf;
      FMemTable.FieldByName('NmCidade').AsString := LPessoa.NmCidade;
      FMemTable.FieldByName('NmBairro').AsString := LPessoa.NmBairro;
      FMemTable.FieldByName('NmLogradouro').AsString := LPessoa.NmLogradouro;
      FMemTable.FieldByName('DsComplemento').AsString := LPessoa.DsComplemento;
      FMemTable.FieldByName('StatusIntegracao').AsString := LPessoa.StatusIntegracao;
      FMemTable.Post;
    end;
  finally
    FMemTable.EnableControls;
  end;
end;

procedure TFrmNavPessoa.ConfigurarMemTable;
begin
  if FMemTable.Active then
    Exit;

  FMemTable.FieldDefs.Clear;
  FMemTable.FieldDefs.Add('IdPessoa', ftLargeint);
  FMemTable.FieldDefs.Add('FlNatureza', ftInteger);
  FMemTable.FieldDefs.Add('DsDocumento', ftString, 20);
  FMemTable.FieldDefs.Add('NmPrimeiro', ftString, 100);
  FMemTable.FieldDefs.Add('NmSegundo', ftString, 100);
  FMemTable.FieldDefs.Add('DtRegistro', ftDate);
  FMemTable.FieldDefs.Add('IdEndereco', ftLargeint);
  FMemTable.FieldDefs.Add('DsCep', ftString, 15);
  FMemTable.FieldDefs.Add('DsUf', ftString, 10);
  FMemTable.FieldDefs.Add('NmCidade', ftString, 100);
  FMemTable.FieldDefs.Add('NmBairro', ftString, 50);
  FMemTable.FieldDefs.Add('NmLogradouro', ftString, 100);
  FMemTable.FieldDefs.Add('DsComplemento', ftString, 100);
  FMemTable.FieldDefs.Add('StatusIntegracao', ftString, 20);
  FMemTable.CreateDataSet;
end;

procedure TFrmNavPessoa.btnEditarClick(Sender: TObject);
begin
  if GetPessoaSelecionadaId = 0 then
    Exit;

  AbrirCadastro(GetPessoaSelecionadaId);
end;

procedure TFrmNavPessoa.btnExcluirClick(Sender: TObject);
begin
  if GetPessoaSelecionadaId = 0 then
    Exit;

  if MessageDlg('Confirma a exclusao do registro selecionado?', mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;

  FPessoaService.Excluir(GetPessoaSelecionadaId);
  AtualizarGrid;
end;

procedure TFrmNavPessoa.btnFecharClick(Sender: TObject);
begin
  Close;
end;

procedure TFrmNavPessoa.btnInserirLoteClick(Sender: TObject);
begin
  with TFrmImportacaoLote.Create(Self) do
    try
      if ShowModal = mrOk then
        AtualizarGrid;
    finally
      Free;
    end;
end;

procedure TFrmNavPessoa.btnLimparFiltrosClick(Sender: TObject);
begin
  cmbFiltroNatureza.ItemIndex := 0;
  edtFiltroDocumento.Clear;
  edtFiltroPrimeiroNome.Clear;
  edtFiltroSegundoNome.Clear;
  edtFiltroCep.Clear;
  edtFiltroUf.Clear;
  edtFiltroCidade.Clear;
  edtFiltroBairro.Clear;
  cmbStatusIntegracao.ItemIndex := 0;
  AtualizarGrid;
end;

procedure TFrmNavPessoa.btnNovoClick(Sender: TObject);
begin
  AbrirCadastro;
end;

function TFrmNavPessoa.CriarFiltro: TPessoaFiltroDTO;
var
  LFiltro: TPessoaFiltroDTO;
begin
  LFiltro := TPessoaFiltroDTO.Create;
  LFiltro.FlNatureza := cmbFiltroNatureza.ItemIndex - 1;
  LFiltro.DsDocumento := Trim(edtFiltroDocumento.Text);
  LFiltro.NmPrimeiro := Trim(edtFiltroPrimeiroNome.Text);
  LFiltro.NmSegundo := Trim(edtFiltroSegundoNome.Text);
  LFiltro.DsCep := Trim(edtFiltroCep.Text);
  LFiltro.DsUf := Trim(edtFiltroUf.Text);
  LFiltro.NmCidade := Trim(edtFiltroCidade.Text);
  LFiltro.NmBairro := Trim(edtFiltroBairro.Text);
  LFiltro.StatusIntegracao := cmbStatusIntegracao.Text;
  Result := LFiltro;
end;

procedure TFrmNavPessoa.dbgPessoasDblClick(Sender: TObject);
begin
  btnEditarClick(Sender);
end;

procedure TFrmNavPessoa.OnChangeFiltrar(Sender: TObject);
begin
  TTimerFiltro.Enabled := False;
  TTimerFiltro.Enabled := True;
end;

procedure TFrmNavPessoa.FormCreate(Sender: TObject);
begin
  FPessoaService := TPessoaServices.Current;
  FCepService := TCepServices.Current;
  FMemTable := TFDMemTable.Create(Self);
  FDataSource := TDataSource.Create(Self);
  FDataSource.DataSet := FMemTable;
  dbgPessoas.DataSource := FDataSource;
  ConfigurarColunasGrid;
  btnAtualizarCepPendentes.Caption := 'Atualizar CEPs';

  AtualizarGrid;
end;

function TFrmNavPessoa.GetPessoaSelecionadaId: Int64;
begin
  Result := 0;
  if not FMemTable.Active or FMemTable.IsEmpty then
    Exit;

  Result := FMemTable.FieldByName('IdPessoa').AsLargeInt;
end;

procedure TFrmNavPessoa.TTimerFiltroTimer(Sender: TObject);
begin
  TTimerFiltro.Enabled := False;
  if FAtualizandoGrid then
    Exit;
  AtualizarGrid;
end;

end.

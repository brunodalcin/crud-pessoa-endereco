unit Domain.PessoaService;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  PessoaCadastroDTO,
  PessoaFiltroDTO,
  Infra.PessoaRepository;

type
  TPessoaService = class
  private
    FPessoaRepository: TPessoaRepository;
    const IMPORT_CHUNK_SIZE = 1000;
    function ListarInterno(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaCadastroDTO>;
    function ParsePessoaLinha(const ALinha: string; const ALineNumber: Integer): TPessoaCadastroDTO;
    class function EscapeJson(const AValue: string): string; static;
    class procedure Validar(const APessoa: TPessoaCadastroDTO); static;
  public
    constructor Create(const APessoaRepository: TPessoaRepository);

    class function ListaToJson(const APessoas: TObjectList<TPessoaCadastroDTO>): string; static;

    function Criar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    function Atualizar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    function ObterPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
    function Listar(const AFiltro: TPessoaFiltroDTO): string;
    function ImportarLote(const APessoas: TObjectList<TPessoaCadastroDTO>): Integer;
    function ImportarLoteTexto(const AConteudo: string): Integer;
    procedure Excluir(const AIdPessoa: Int64);
  end;

implementation

uses
  System.Classes;

constructor TPessoaService.Create(const APessoaRepository: TPessoaRepository);
begin
  inherited Create;
  FPessoaRepository := APessoaRepository;
end;

function TPessoaService.Criar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
begin
  Validar(APessoa);
  Result := FPessoaRepository.Add(APessoa);
end;

function TPessoaService.Atualizar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
begin
  Validar(APessoa);
  Result := FPessoaRepository.Update(APessoa);
end;

procedure TPessoaService.Excluir(const AIdPessoa: Int64);
begin
  if AIdPessoa <= 0 then
    raise Exception.Create('Id da pessoa invalido para exclusao.');

  FPessoaRepository.Delete(AIdPessoa);
end;

function TPessoaService.ObterPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
begin
  if AIdPessoa <= 0 then
    raise Exception.Create('Id da pessoa invalido para consulta.');

  Result := FPessoaRepository.GetById(AIdPessoa);
end;

function TPessoaService.Listar(const AFiltro: TPessoaFiltroDTO): string;
var
  LPessoas: TObjectList<TPessoaCadastroDTO>;
begin
  LPessoas := ListarInterno(AFiltro);
  try
    Result := ListaToJson(LPessoas);
  finally
    LPessoas.Free;
  end;
end;

function TPessoaService.ListarInterno(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaCadastroDTO>;
begin
  Result := FPessoaRepository.ListByFiltro(AFiltro);
end;

function TPessoaService.ParsePessoaLinha(const ALinha: string;
  const ALineNumber: Integer): TPessoaCadastroDTO;
var
  LPartes: TArray<string>;
begin
  LPartes := Trim(ALinha).Split([';']);
  if Length(LPartes) < 5 then
    raise Exception.CreateFmt('Linha %d invalida. Use natureza;documento;primeiro;segundo;cep.', [ALineNumber]);

  Result := TPessoaCadastroDTO.Create;
  Result.FlNatureza := StrToIntDef(Trim(LPartes[0]), 0);
  Result.DsDocumento := Trim(LPartes[1]);
  Result.NmPrimeiro := Trim(LPartes[2]);
  Result.NmSegundo := Trim(LPartes[3]);
  Result.Endereco.DsCep := Trim(LPartes[4]);
  Result.DtRegistro := Date;
end;

function TPessoaService.ImportarLote(const APessoas: TObjectList<TPessoaCadastroDTO>): Integer;
var
  LPessoaEntrada: TPessoaCadastroDTO;
begin
  Result := 0;
  if APessoas = nil then
    Exit;

  for LPessoaEntrada in APessoas do
    Validar(LPessoaEntrada);

  Result := FPessoaRepository.AddRange(APessoas);
end;

function TPessoaService.ImportarLoteTexto(const AConteudo: string): Integer;
var
  LLinhas: TStringList;
  LChunk: TObjectList<TPessoaCadastroDTO>;
  LLinha: string;
  LLineNumber: Integer;
begin
  Result := 0;
  LLinhas := TStringList.Create;
  LChunk := TObjectList<TPessoaCadastroDTO>.Create(True);
  try
    LLinhas.Text := AConteudo;
    LLineNumber := 0;
    for LLinha in LLinhas do
    begin
      Inc(LLineNumber);
      if Trim(LLinha) = '' then
        Continue;

      LChunk.Add(ParsePessoaLinha(LLinha, LLineNumber));
      if LChunk.Count >= IMPORT_CHUNK_SIZE then
      begin
        Inc(Result, ImportarLote(LChunk));
        LChunk.Clear;
      end;
    end;

    if LChunk.Count > 0 then
      Inc(Result, ImportarLote(LChunk));
  finally
    LChunk.Free;
    LLinhas.Free;
  end;
end;

class function TPessoaService.EscapeJson(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

class function TPessoaService.ListaToJson(const APessoas: TObjectList<TPessoaCadastroDTO>): string;
var
  I: Integer;
begin
  Result := '[';
  for I := 0 to APessoas.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + APessoas[I].ToJson;
  end;
  Result := Result + ']';
end;

class procedure TPessoaService.Validar(const APessoa: TPessoaCadastroDTO);
begin
  if APessoa = nil then
    raise Exception.Create('Pessoa não informada.');

  if Trim(APessoa.DsDocumento) = '' then
    raise Exception.Create('Documento obrigatório.');

  if Trim(APessoa.NmPrimeiro) = '' then
    raise Exception.Create('Primeiro nome obrigatório.');

  if Trim(APessoa.NmSegundo) = '' then
    raise Exception.Create('Segundo nome obrigatório.');

  if (APessoa.Endereco = nil) or (Trim(APessoa.Endereco.DsCep) = '') then
    raise Exception.Create('CEP obrigatório.');
end;

end.

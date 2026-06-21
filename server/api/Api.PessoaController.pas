unit Api.PessoaController;

interface

uses
  System.Generics.Collections,
  PessoaCadastroDTO,
  PessoaFiltroDTO,
  Domain.PessoaService;

type
  TPessoaController = class
  private
    FPessoaService: TPessoaService;
  public
    constructor Create;
    destructor Destroy; override;

    function Post(const APessoa: TPessoaCadastroDTO): string;
    function PostLote(const APessoas: TObjectList<TPessoaCadastroDTO>): string;
    function PostLoteTexto(const AConteudo: string): string;
    function Put(const APessoa: TPessoaCadastroDTO): string;
    function GetById(const AIdPessoa: Int64): string;
    function GetAll(const AFiltro: TPessoaFiltroDTO): string;
    function Delete(const AIdPessoa: Int64): string;
  end;

implementation

uses
  System.SysUtils,
  Infra.AppContext;

constructor TPessoaController.Create;
begin
  inherited Create;
  FPessoaService := TPessoaService.Create(TAppContext.PessoaRepository);
end;

destructor TPessoaController.Destroy;
begin
  FPessoaService.Free;
  inherited;
end;

function TPessoaController.Delete(const AIdPessoa: Int64): string;
begin
  FPessoaService.Excluir(AIdPessoa);
  Result := '{"success":true,"message":"Pessoa excluida com sucesso."}';
end;

function TPessoaController.GetAll(const AFiltro: TPessoaFiltroDTO): string;
begin
  Result := Format('{"success":true,"data":%s}', [FPessoaService.Listar(AFiltro)]);
end;

function TPessoaController.GetById(const AIdPessoa: Int64): string;
var
  LPessoa: TPessoaCadastroDTO;
begin
  LPessoa := FPessoaService.ObterPorId(AIdPessoa);
  try
    if LPessoa = nil then
      Exit('{"success":false,"message":"Pessoa nao encontrada."}');

    Result := Format('{"success":true,"data":%s}', [LPessoa.ToJson]);
  finally
    LPessoa.Free;
  end;
end;

function TPessoaController.Post(const APessoa: TPessoaCadastroDTO): string;
var
  LPessoa: TPessoaCadastroDTO;
begin
  LPessoa := FPessoaService.Criar(APessoa);
  try
    Result := Format('{"success":true,"data":%s}', [LPessoa.ToJson]);
  finally
    LPessoa.Free;
  end;
end;

function TPessoaController.PostLote(const APessoas: TObjectList<TPessoaCadastroDTO>): string;
var
  LQuantidade: Integer;
begin
  LQuantidade := FPessoaService.ImportarLote(APessoas);
  Result := Format('{"success":true,"processed":%d}', [LQuantidade]);
end;

function TPessoaController.PostLoteTexto(const AConteudo: string): string;
var
  LQuantidade: Integer;
begin
  LQuantidade := FPessoaService.ImportarLoteTexto(AConteudo);
  Result := Format('{"success":true,"processed":%d}', [LQuantidade]);
end;

function TPessoaController.Put(const APessoa: TPessoaCadastroDTO): string;
var
  LPessoa: TPessoaCadastroDTO;
begin
  LPessoa := FPessoaService.Atualizar(APessoa);
  try
    Result := Format('{"success":true,"data":%s}', [LPessoa.ToJson]);
  finally
    LPessoa.Free;
  end;
end;

end.

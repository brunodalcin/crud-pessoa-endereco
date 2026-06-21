unit Api.CepController;

interface

uses
  Domain.CepService;

type
  TCepController = class
  private
    FCepService: TCepService;
  public
    constructor Create;
    destructor Destroy; override;

    function Consultar(const ACep: string): string;
    function AtualizarPessoaPorId(const AIdPessoa: Int64): string;
    function AtualizarPendentes: string;
  end;

implementation

uses
  System.SysUtils,
  CepAtualizacaoResumoDTO,
  EnderecoIntegracaoDTO,
  PessoaCadastroDTO,
  Domain.PessoaService,
  Infra.AppContext;

function EscapeJson(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

constructor TCepController.Create;
begin
  inherited Create;
  FCepService := TCepService.Create(TAppContext.PessoaRepository, TAppContext.ViaCepService);
end;

destructor TCepController.Destroy;
begin
  FCepService.Free;
  inherited;
end;

function TCepController.Consultar(const ACep: string): string;
var
  LEndereco: TEnderecoIntegracaoDTO;
begin
  LEndereco := FCepService.ConsultarCep(ACep);
  try
    Result := Format(
      '{"success":true,"data":%s}',
      [LEndereco.ToJson]
    );
  finally
    LEndereco.Free;
  end;
end;

function TCepController.AtualizarPessoaPorId(const AIdPessoa: Int64): string;
var
  LPessoa: TPessoaCadastroDTO;
begin
  LPessoa := FCepService.AtualizarPessoaPorId(AIdPessoa);
  try
    Result := Format('{"success":true,"data":%s}', [LPessoa.ToJson]);
  finally
    LPessoa.Free;
  end;
end;

function TCepController.AtualizarPendentes: string;
var
  LResumo: TCepAtualizacaoResumoDTO;
begin
  LResumo := FCepService.AtualizarPendentes;
  try
    Result := Format(
      '{"success":true,"data":{"total":%d,"processados":%d,"atualizados":%d,"falhas":%d,"mensagem":"%s"}}',
      [LResumo.Total, LResumo.Processados, LResumo.Atualizados, LResumo.Falhas, EscapeJson(LResumo.Mensagem)]);
  finally
    LResumo.Free;
  end;
end;

end.

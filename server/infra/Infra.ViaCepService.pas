unit Infra.ViaCepService;

interface

uses
  EnderecoIntegracaoDTO,
  System.Net.HttpClient;

type
  TViaCepService = class
  private
    FHttp: THTTPClient;
    class function NormalizarCep(const ACep: string): string; static;
  public
    constructor Create;
    destructor Destroy;
    function Consultar(const ACep: string): TEnderecoIntegracaoDTO;
  end;

implementation

uses
  System.SysUtils,
  System.JSON,
  System.Classes;

constructor TViaCepService.Create;
begin
  inherited Create;
  FHttp := THTTPClient.Create;
  FHttp.ConnectionTimeout := 15000;
  FHttp.ResponseTimeout := 45000;
end;

destructor TViaCepService.Destroy;
begin
  FHttp.Free;
  inherited;
end;

function TViaCepService.Consultar(const ACep: string): TEnderecoIntegracaoDTO;
var
  LResponse: IHTTPResponse;
  LJsonValue: TJSONValue;
  LJsonObject: TJSONObject;
  LNormalizedCep: string;

  function GetJsonValue(const AName: string): string;
  var
    LPair: TJSONPair;
  begin
    Result := '';
    LPair := LJsonObject.Get(AName);
    if LPair <> nil then
      Result := LPair.JsonValue.Value;
  end;

begin
  LNormalizedCep := NormalizarCep(ACep);
  if LNormalizedCep = '' then
    raise Exception.Create('Informe um CEP para consulta.');

  if Length(LNormalizedCep) <> 8 then
    raise Exception.Create('CEP inválido precisa ter 8 digitos.');

  Result := TEnderecoIntegracaoDTO.Create;
  try
    if FHttp = nil then
      raise Exception.Create('Cliente HTTP do ViaCEP nao inicializado.');

    LResponse := FHttp.Get(Format('https://viacep.com.br/ws/%s/json/', [LNormalizedCep]));
  except
    on E: Exception do
      raise Exception.Create('Não foi possivel consultar o ViaCEP. ' + E.Message);
  end;

  if LResponse.StatusCode <> 200 then
    raise Exception.Create('Não foi possivel consultar o ViaCEP.');

    LJsonValue := TJSONObject.ParseJSONValue(LResponse.ContentAsString(TEncoding.UTF8));
    try
      if not (LJsonValue is TJSONObject) then
        raise Exception.Create('Retorno inválido do ViaCEP.');

      LJsonObject := TJSONObject(LJsonValue);

      //se existe o cep mas a api nao tem na base eu vou salvar ele vazio
      if SameText(GetJsonValue('erro'), 'true') then
      begin
        Result.DsUf := '';
        Result.NmCidade := '';
        Result.NmBairro := '';
        Result.NmLogradouro := '';
        Result.DsComplemento := '';
        Exit;
      end;

      Result.DsUf := GetJsonValue('uf');
      Result.NmCidade := GetJsonValue('localidade');
      Result.NmBairro := GetJsonValue('bairro');
      Result.NmLogradouro := GetJsonValue('logradouro');
      Result.DsComplemento := GetJsonValue('complemento');
    finally
      LJsonValue.Free;
    end;
end;

class function TViaCepService.NormalizarCep(const ACep: string): string;
var
  LChar: Char;
begin
  Result := '';
  for LChar in Trim(ACep) do
    if CharInSet(LChar, ['0'..'9']) then
      Result := Result + LChar;
end;

end.

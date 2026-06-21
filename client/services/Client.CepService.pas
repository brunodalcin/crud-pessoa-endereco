unit Client.CepService;

interface

uses
  PessoaCadastroDTO,
  CepAtualizacaoResumoDTO,
  EnderecoIntegracaoDTO;

type
  IClientCepService = interface
    ['{85B3E0BB-B080-4C4E-8A42-073D505AAEB6}']
    function ConsultarCep(const ACep: string): TEnderecoIntegracaoDTO;
    function AtualizarPendentes: TCepAtualizacaoResumoDTO;
  end;

  TCepServices = class
  strict private
    class var FSingleton: IClientCepService;
  public
    class function Current: IClientCepService; static;
  end;

implementation

uses
  System.SysUtils,
  System.JSON,
  System.Classes,
  System.Net.HttpClient,
  Client.ConfigService,
  Client.PessoaService;

type
  TClientCepService = class(TInterfacedObject, IClientCepService)
  strict private
    function CreateHttpClient: THTTPClient;
    class function ParsePessoaFromResponse(const AJson: string): TPessoaCadastroDTO; static;
    class function ParseResumoFromResponse(const AJson: string): TCepAtualizacaoResumoDTO; static;
  public
    function ConsultarCep(const ACep: string): TEnderecoIntegracaoDTO;
    function AtualizarPendentes: TCepAtualizacaoResumoDTO;
  end;

class function TCepServices.Current: IClientCepService;
begin
  if FSingleton = nil then
    FSingleton := TClientCepService.Create;

  Result := FSingleton;
end;

function TClientCepService.CreateHttpClient: THTTPClient;
var
  LConfig: TClientConfig;
begin
  LConfig := TClientConfigService.Load;
  Result := THTTPClient.Create;
  Result.ConnectionTimeout := LConfig.TimeoutMs;
  Result.ResponseTimeout := LConfig.TimeoutMs;
end;

function TClientCepService.AtualizarPendentes: TCepAtualizacaoResumoDTO;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
  LBody: TStringStream;
begin
  Result := nil;
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  LClient.ResponseTimeout := 900000;
  LBody := TStringStream.Create('', TEncoding.UTF8);
  try
    LResponse := LClient.Post(LConfig.BaseUrl + '/cep/pendentes', LBody, nil);

    //desconsiderar 405 pois é caso o CEP não existe na base de dados
    if (LResponse.StatusCode >= 300) and (LResponse.StatusCode <> 405) then
      raise Exception.Create('Falha ao atualizar CEPs pendentes pela API.');
    Result := ParseResumoFromResponse(LResponse.ContentAsString(TEncoding.UTF8));
  finally
    LBody.Free;
    LClient.Free;
  end;
end;

function TClientCepService.ConsultarCep(const ACep: string): TEnderecoIntegracaoDTO;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
  LData: TJSONObject;

  function GetValue(const AContainer: TJSONObject; const AName: string): string;
  var
    LValue: TJSONValue;
  begin
    Result := '';
    if AContainer = nil then
      Exit;
    LValue := AContainer.Values[AName];
    if LValue <> nil then
      Result := LValue.Value;
  end;

begin
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  try
    LResponse := LClient.Get(Format('%s/cep/%s', [LConfig.BaseUrl, ACep]));
    //if LResponse.StatusCode = 405 then
    //  raise Exception.Create('CEP não está na base de dados.');

    if LResponse.StatusCode >= 300 then
      raise Exception.Create('Falha ao consultar CEP pela API.');

    Result := TEnderecoIntegracaoDTO.Create;
    LJsonValue := TJSONObject.ParseJSONValue(LResponse.ContentAsString(TEncoding.UTF8));
    try
      if not (LJsonValue is TJSONObject) then
        raise Exception.Create('Resposta inválida da API de CEP.');

      LRoot := TJSONObject(LJsonValue);
      if not (LRoot.Values['data'] is TJSONObject) then
        raise Exception.Create('Dados de CEP nao retornados pela API.');

      LData := TJSONObject(LRoot.Values['data']);
      Result.DsUf := GetValue(LData, 'dsUf');
      Result.NmCidade := GetValue(LData, 'nmCidade');
      Result.NmBairro := GetValue(LData, 'nmBairro');
      Result.NmLogradouro := GetValue(LData, 'nmLogradouro');
      Result.DsComplemento := GetValue(LData, 'dsComplemento');
    finally
      LJsonValue.Free;
    end;
  finally
    LClient.Free;
  end;
end;

class function TClientCepService.ParsePessoaFromResponse(const AJson: string): TPessoaCadastroDTO;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
  LData: TJSONObject;

  function GetValue(const AContainer: TJSONObject; const AName: string): string;
  var
    LValue: TJSONValue;
  begin
    Result := '';
    if AContainer = nil then
      Exit;
    LValue := AContainer.Values[AName];
    if LValue <> nil then
      Result := LValue.Value;
  end;

begin
  Result := nil;
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Resposta invalida da API.');

    LRoot := TJSONObject(LJsonValue);
    if not (LRoot.Values['data'] is TJSONObject) then
      raise Exception.Create('Dados da pessoa nao retornados pela API.');

    LData := TJSONObject(LRoot.Values['data']);
    Result := TPessoaCadastroDTO.Create;
    Result.IdPessoa := StrToInt64Def(GetValue(LData, 'idPessoa'), 0);
    Result.FlNatureza := StrToIntDef(GetValue(LData, 'flNatureza'), 0);
    Result.DsDocumento := GetValue(LData, 'dsDocumento');
    Result.NmPrimeiro := GetValue(LData, 'nmPrimeiro');
    Result.NmSegundo := GetValue(LData, 'nmSegundo');
    Result.DtRegistro := Date;
    if LData.Values['endereco'] is TJSONObject then
    begin
      Result.Endereco.IdEndereco := StrToInt64Def(GetValue(TJSONObject(LData.Values['endereco']), 'idEndereco'), 0);
      Result.Endereco.IdPessoa := StrToInt64Def(GetValue(TJSONObject(LData.Values['endereco']), 'idPessoa'), Result.IdPessoa);
      Result.Endereco.DsCep := GetValue(TJSONObject(LData.Values['endereco']), 'dsCep');
    end;
    if LData.Values['enderecoIntegracao'] is TJSONObject then
    begin
      Result.EnderecoIntegracao.IdEndereco := StrToInt64Def(GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'idEndereco'), 0);
      Result.EnderecoIntegracao.DsUf := GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'dsUf');
      Result.EnderecoIntegracao.NmCidade := GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'nmCidade');
      Result.EnderecoIntegracao.NmBairro := GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'nmBairro');
      Result.EnderecoIntegracao.NmLogradouro := GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'nmLogradouro');
      Result.EnderecoIntegracao.DsComplemento := GetValue(TJSONObject(LData.Values['enderecoIntegracao']), 'dsComplemento');
    end;
  finally
    LJsonValue.Free;
  end;
end;

class function TClientCepService.ParseResumoFromResponse(const AJson: string): TCepAtualizacaoResumoDTO;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
  LData: TJSONObject;

  function GetValue(const AContainer: TJSONObject; const AName: string): string;
  var
    LValue: TJSONValue;
  begin
    Result := '';
    if AContainer = nil then
      Exit;
    LValue := AContainer.Values[AName];
    if LValue <> nil then
      Result := LValue.Value;
  end;

begin
  Result := nil;
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Resposta invalida da API.');

    LRoot := TJSONObject(LJsonValue);
    if not (LRoot.Values['data'] is TJSONObject) then
      raise Exception.Create('Resumo da atualizacao de CEP nao retornado pela API.');

    LData := TJSONObject(LRoot.Values['data']);
    Result := TCepAtualizacaoResumoDTO.Create;
    Result.Total := StrToIntDef(GetValue(LData, 'total'), 0);
    Result.Processados := StrToIntDef(GetValue(LData, 'processados'), 0);
    Result.Atualizados := StrToIntDef(GetValue(LData, 'atualizados'), 0);
    Result.Falhas := StrToIntDef(GetValue(LData, 'falhas'), 0);
    Result.Mensagem := GetValue(LData, 'mensagem');
  finally
    LJsonValue.Free;
  end;
end;

end.

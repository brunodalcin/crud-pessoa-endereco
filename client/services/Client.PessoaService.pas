unit Client.PessoaService;

interface

uses
  System.Generics.Collections,
  System.Classes,
  PessoaCadastroDTO,
  PessoaConsultaDTO,
  PessoaFiltroDTO;

type
  TLoteChunkResultado = record
    Processed: Integer;
  end;

  IClientPessoaService = interface
    ['{DCC18DFB-194A-4400-B15A-C75F62928F74}']
    function Listar(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaConsultaDTO>;
    function ObterPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
    function Salvar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    procedure Excluir(const AIdPessoa: Int64);
    function ImportarLoteTexto(const AConteudo: string): Integer;
  end;

  TPessoaServices = class
  strict private
    class var FSingleton: IClientPessoaService;
  public
    class function Current: IClientPessoaService; static;
  end;

implementation

uses
  System.SysUtils,
  System.JSON,
  System.DateUtils,
  System.NetEncoding,
  System.Net.HttpClient,
  System.Net.URLClient,
  Client.ConfigService;

type
  TClientPessoaService = class(TInterfacedObject, IClientPessoaService)
  strict private
    function CreateHttpClient: THTTPClient;
    class function BuildFiltroQueryString(const AFiltro: TPessoaFiltroDTO): string; static;
    class function ExtractApiError(const AResponse: IHTTPResponse; const AFallback: string): string; static;
    class function ParseLoteChunkResult(const AJson: string): TLoteChunkResultado; static;
    class function PessoaToJson(const APessoa: TPessoaCadastroDTO): string; static;
    class function PessoasToJson(const APessoas: TObjectList<TPessoaCadastroDTO>): string; static;
    class function ParsePessoa(const AObject: TJSONObject): TPessoaCadastroDTO; static;
    class function ParsePessoaFromResponse(const AJson: string): TPessoaCadastroDTO; static;
    class function ParseListaFromResponse(const AJson: string): TObjectList<TPessoaConsultaDTO>; static;
  public
    function Listar(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaConsultaDTO>;
    function ObterPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
    function Salvar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    procedure Excluir(const AIdPessoa: Int64);
    function ImportarLoteTexto(const AConteudo: string): Integer;
  end;

class function TPessoaServices.Current: IClientPessoaService;
begin
  if FSingleton = nil then
    FSingleton := TClientPessoaService.Create;
  Result := FSingleton;
end;

class function TClientPessoaService.BuildFiltroQueryString(const AFiltro: TPessoaFiltroDTO): string;
  procedure AddParam(const AName, AValue: string; const AParams: TStringList);
  begin
    if Trim(AValue) <> '' then
      AParams.Add(AName + '=' + TNetEncoding.URL.EncodeQuery(Trim(AValue)));
  end;

var
  LParams: TStringList;
  I: Integer;
begin
  Result := '';
  if AFiltro = nil then
    Exit;

  LParams := TStringList.Create;
  try
    if AFiltro.FlNatureza >= 0 then
      LParams.Add('flNatureza=' + AFiltro.FlNatureza.ToString);
    AddParam('dsDocumento', AFiltro.DsDocumento, LParams);
    AddParam('nmPrimeiro', AFiltro.NmPrimeiro, LParams);
    AddParam('nmSegundo', AFiltro.NmSegundo, LParams);
    AddParam('dsCep', AFiltro.DsCep, LParams);
    AddParam('dsUf', AFiltro.DsUf, LParams);
    AddParam('nmCidade', AFiltro.NmCidade, LParams);
    AddParam('nmBairro', AFiltro.NmBairro, LParams);
    if not SameText(Trim(AFiltro.StatusIntegracao), '') and
       not SameText(Trim(AFiltro.StatusIntegracao), 'Todos') then
      AddParam('statusIntegracao', AFiltro.StatusIntegracao, LParams);

    if LParams.Count > 0 then
    begin
      Result := '?';
      for I := 0 to LParams.Count - 1 do
      begin
        if I > 0 then
          Result := Result + '&';
        Result := Result + LParams[I];
      end;
    end;
  finally
    LParams.Free;
  end;
end;

class function TClientPessoaService.ExtractApiError(const AResponse: IHTTPResponse;
  const AFallback: string): string;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
begin
  Result := AFallback;
  if AResponse = nil then
    Exit;

  LJsonValue := TJSONObject.ParseJSONValue(AResponse.ContentAsString(TEncoding.UTF8));
  try
    if LJsonValue is TJSONObject then
    begin
      LRoot := TJSONObject(LJsonValue);
      if (LRoot.Values['message'] <> nil) and (Trim(LRoot.Values['message'].Value) <> '') then
        Exit(LRoot.Values['message'].Value);
    end;
  finally
    LJsonValue.Free;
  end;

  if Trim(AResponse.StatusText) <> '' then
    Result := AFallback + ' ' + AResponse.StatusText;
end;

function TClientPessoaService.CreateHttpClient: THTTPClient;
var
  LConfig: TClientConfig;
begin
  LConfig := TClientConfigService.Load;
  Result := THTTPClient.Create;
  Result.ConnectionTimeout := LConfig.TimeoutMs;
  Result.ResponseTimeout := LConfig.TimeoutMs;
end;

procedure TClientPessoaService.Excluir(const AIdPessoa: Int64);
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
begin
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  try
    LResponse := LClient.Delete(Format('%s/pessoas/%d', [LConfig.BaseUrl, AIdPessoa]));
    if LResponse.StatusCode >= 300 then
      raise Exception.Create('Falha ao excluir pessoa via API.');
  finally
    LClient.Free;
  end;
end;

function TClientPessoaService.ImportarLoteTexto(const AConteudo: string): Integer;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
  LBody: TStringStream;
  LResultado: TLoteChunkResultado;
begin
  Result := 0;
  if Trim(AConteudo) = '' then
    Exit;

  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  if LClient.ResponseTimeout < 900000 then
    LClient.ResponseTimeout := 900000;
  LBody := TStringStream.Create(AConteudo, TEncoding.UTF8);
  try
    LBody.Position := 0;
    LResponse := LClient.Post(LConfig.BaseUrl + '/pessoas/importacao-texto', LBody, nil,
      [TNetHeader.Create('Content-Type', 'text/plain; charset=utf-8')]);
    if LResponse.StatusCode >= 300 then
      raise Exception.Create(ExtractApiError(LResponse, 'Falha ao importar lote texto via API.'));

    LResultado := ParseLoteChunkResult(LResponse.ContentAsString(TEncoding.UTF8));
    Result := LResultado.Processed;
  finally
    LBody.Free;
    LClient.Free;
  end;
end;

function TClientPessoaService.Listar(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaConsultaDTO>;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
begin
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  try
    LResponse := LClient.Get(LConfig.BaseUrl + '/pessoas' + BuildFiltroQueryString(AFiltro));
    if LResponse.StatusCode >= 300 then
      raise Exception.Create(ExtractApiError(LResponse, 'Falha ao listar pessoas via API.'));

    Result := ParseListaFromResponse(LResponse.ContentAsString(TEncoding.UTF8));
  finally
    LClient.Free;
  end;
end;

function TClientPessoaService.ObterPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
begin
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  try
    LResponse := LClient.Get(Format('%s/pessoas/%d', [LConfig.BaseUrl, AIdPessoa]));
    if LResponse.StatusCode >= 300 then
      raise Exception.Create(ExtractApiError(LResponse, 'Falha ao consultar pessoa via API.'));

    Result := ParsePessoaFromResponse(LResponse.ContentAsString(TEncoding.UTF8));
  finally
    LClient.Free;
  end;
end;

class function TClientPessoaService.ParseListaFromResponse(const AJson: string): TObjectList<TPessoaConsultaDTO>;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
  LData: TJSONArray;
  I: Integer;
  LPessoa: TPessoaCadastroDTO;
  LItem: TPessoaConsultaDTO;
begin
  Result := TObjectList<TPessoaConsultaDTO>.Create(True);
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Resposta invalida da API.');

    LRoot := TJSONObject(LJsonValue);
    if not (LRoot.Values['data'] is TJSONArray) then
      Exit;

    LData := TJSONArray(LRoot.Values['data']);
    for I := 0 to LData.Count - 1 do
    begin
      LPessoa := ParsePessoa(LData.Items[I] as TJSONObject);
      try
        LItem := TPessoaConsultaDTO.Create;
        LItem.AssignFromCadastro(LPessoa);
        Result.Add(LItem);
      finally
        LPessoa.Free;
      end;
    end;
  finally
    LJsonValue.Free;
  end;
end;

class function TClientPessoaService.ParsePessoa(const AObject: TJSONObject): TPessoaCadastroDTO;
var
  LEndereco: TJSONObject;
  LIntegracao: TJSONObject;
  LDateText: string;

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
  Result := TPessoaCadastroDTO.Create;
  Result.IdPessoa := StrToInt64Def(GetValue(AObject, 'idPessoa'), 0);
  Result.FlNatureza := StrToIntDef(GetValue(AObject, 'flNatureza'), 0);
  Result.DsDocumento := GetValue(AObject, 'dsDocumento');
  Result.NmPrimeiro := GetValue(AObject, 'nmPrimeiro');
  Result.NmSegundo := GetValue(AObject, 'nmSegundo');
  LDateText := GetValue(AObject, 'dtRegistro');
  if LDateText <> '' then
    Result.DtRegistro := ISO8601ToDate(LDateText, False)
  else
    Result.DtRegistro := Date;

  if AObject.Values['endereco'] is TJSONObject then
  begin
    LEndereco := TJSONObject(AObject.Values['endereco']);
    Result.Endereco.IdEndereco := StrToInt64Def(GetValue(LEndereco, 'idEndereco'), 0);
    Result.Endereco.IdPessoa := StrToInt64Def(GetValue(LEndereco, 'idPessoa'), Result.IdPessoa);
    Result.Endereco.DsCep := GetValue(LEndereco, 'dsCep');
  end;

  if AObject.Values['enderecoIntegracao'] is TJSONObject then
  begin
    LIntegracao := TJSONObject(AObject.Values['enderecoIntegracao']);
    Result.EnderecoIntegracao.IdEndereco := StrToInt64Def(GetValue(LIntegracao, 'idEndereco'), 0);
    Result.EnderecoIntegracao.DsUf := GetValue(LIntegracao, 'dsUf');
    Result.EnderecoIntegracao.NmCidade := GetValue(LIntegracao, 'nmCidade');
    Result.EnderecoIntegracao.NmBairro := GetValue(LIntegracao, 'nmBairro');
    Result.EnderecoIntegracao.NmLogradouro := GetValue(LIntegracao, 'nmLogradouro');
    Result.EnderecoIntegracao.DsComplemento := GetValue(LIntegracao, 'dsComplemento');
  end;
end;

class function TClientPessoaService.ParsePessoaFromResponse(const AJson: string): TPessoaCadastroDTO;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
  LMessage: string;
begin
  Result := nil;
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Resposta invalida da API.');

    LRoot := TJSONObject(LJsonValue);
    if LRoot.Values['data'] is TJSONObject then
      Result := ParsePessoa(TJSONObject(LRoot.Values['data']))
    else
    begin
      LMessage := '';
      if LRoot.Values['message'] <> nil then
        LMessage := LRoot.Values['message'].Value;
      if LMessage = '' then
        LMessage := 'Falha na API.';
      raise Exception.Create(LMessage);
    end;
  finally
    LJsonValue.Free;
  end;
end;

class function TClientPessoaService.ParseLoteChunkResult(const AJson: string): TLoteChunkResultado;
var
  LJsonValue: TJSONValue;
  LRoot: TJSONObject;
begin
  Result.Processed := 0;
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Resposta invalida da API para importacao em lote.');

    LRoot := TJSONObject(LJsonValue);
    if LRoot.Values['processed'] <> nil then
      Result.Processed := StrToIntDef(LRoot.Values['processed'].Value, 0)
    else if LRoot.Values['message'] <> nil then
      raise Exception.Create(LRoot.Values['message'].Value)
    else
      raise Exception.Create('Quantidade processada nao retornada pela API.');
  finally
    LJsonValue.Free;
  end;
end;


class function TClientPessoaService.PessoaToJson(const APessoa: TPessoaCadastroDTO): string;
begin
  Result := Format(
    '{"idPessoa":%d,"flNatureza":%d,"dsDocumento":"%s","nmPrimeiro":"%s","nmSegundo":"%s",' +
    '"dtRegistro":"%s","endereco":{"idEndereco":%d,"dsCep":"%s"},' +
    '"enderecoIntegracao":{"idEndereco":%d,"dsUf":"%s","nmCidade":"%s","nmBairro":"%s",' +
    '"nmLogradouro":"%s","dsComplemento":"%s"}}',
    [
      APessoa.IdPessoa,
      APessoa.FlNatureza,
      StringReplace(APessoa.DsDocumento, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.NmPrimeiro, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.NmSegundo, '"', '\"', [rfReplaceAll]),
      FormatDateTime('yyyy-mm-dd', APessoa.DtRegistro),
      APessoa.Endereco.IdEndereco,
      StringReplace(APessoa.Endereco.DsCep, '"', '\"', [rfReplaceAll]),
      APessoa.EnderecoIntegracao.IdEndereco,
      StringReplace(APessoa.EnderecoIntegracao.DsUf, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.EnderecoIntegracao.NmCidade, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.EnderecoIntegracao.NmBairro, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.EnderecoIntegracao.NmLogradouro, '"', '\"', [rfReplaceAll]),
      StringReplace(APessoa.EnderecoIntegracao.DsComplemento, '"', '\"', [rfReplaceAll])
     ]);
end;

class function TClientPessoaService.PessoasToJson(
  const APessoas: TObjectList<TPessoaCadastroDTO>): string;
var
  I: Integer;
begin
  Result := '[';
  for I := 0 to APessoas.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + PessoaToJson(APessoas[I]);
  end;
  Result := Result + ']';
end;

function TClientPessoaService.Salvar(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
var
  LClient: THTTPClient;
  LConfig: TClientConfig;
  LResponse: IHTTPResponse;
  LBody: TStringStream;
  LUrl: string;
begin
  LConfig := TClientConfigService.Load;
  LClient := CreateHttpClient;
  LBody := TStringStream.Create(PessoaToJson(APessoa), TEncoding.UTF8);
  try
    if APessoa.IdPessoa = 0 then
      LUrl := LConfig.BaseUrl + '/pessoas'
    else
      LUrl := Format('%s/pessoas/%d', [LConfig.BaseUrl, APessoa.IdPessoa]);

    LBody.Position := 0;
    if APessoa.IdPessoa = 0 then
      LResponse := LClient.Post(LUrl, LBody, nil, [TNetHeader.Create('Content-Type', 'application/json')])
    else
      LResponse := LClient.Put(LUrl, LBody, nil, [TNetHeader.Create('Content-Type', 'application/json')]);

    if LResponse.StatusCode >= 300 then
      raise Exception.Create(ExtractApiError(LResponse, 'Falha ao salvar pessoa via API.'));

    Result := ParsePessoaFromResponse(LResponse.ContentAsString(TEncoding.UTF8));
  finally
    LBody.Free;
    LClient.Free;
  end;
end;

end.

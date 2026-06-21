unit Api.HttpServer;

interface

uses
  IdCustomHTTPServer,
  IdContext,
  IdHTTPServer,
  System.IOUtils;

type
  TApiHttpServer = class
  private
    FServer: TIdHTTPServer;
    function GetIsActive: Boolean;
    procedure HandleRequest(AContext: TIdContext;
      ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Start;
    procedure Stop;

    property IsActive: Boolean read GetIsActive;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  System.Generics.Collections,
  System.JSON,
  System.DateUtils,
  PessoaCadastroDTO,
  PessoaFiltroDTO,
  EnderecoDTO,
  EnderecoIntegracaoDTO,
  Api.PessoaController,
  Api.CepController,
  Infra.AppContext;

function JsonError(const AMessage: string): string;
begin
  Result := Format('{"success":false,"message":"%s"}',
    [StringReplace(AMessage, '"', '\"', [rfReplaceAll])]);
end;

function SplitPath(const APath: string): TArray<string>;
var
  LPath: string;
  LParts: TArray<string>;
  LItem: string;
  LResult: TArray<string>;
  LCount: Integer;
begin
  LPath := StringReplace(APath, '\', '/', [rfReplaceAll]);
  LPath := Trim(LPath);
  if StartsText('/', LPath) then
    Delete(LPath, 1, 1);
  if EndsText('/', LPath) then
    Delete(LPath, Length(LPath), 1);

  if LPath = '' then begin
    Result := nil;
    Exit;
  end;

  LParts := LPath.Split(['/']);
  SetLength(LResult, Length(LParts));
  LCount := 0;
  for LItem in LParts do
  begin
    if Trim(LItem) = '' then
      Continue;
    LResult[LCount] := LItem;
    Inc(LCount);
  end;
  SetLength(LResult, LCount);
  Result := LResult;
end;

function ReadRequestBody(const ARequestInfo: TIdHTTPRequestInfo): string;
var
  LStringStream: TStringStream;
begin
  if ARequestInfo.PostStream = nil then
    Exit(ARequestInfo.UnparsedParams);

  LStringStream := TStringStream.Create('', TEncoding.UTF8);
  try
    ARequestInfo.PostStream.Position := 0;
    LStringStream.CopyFrom(ARequestInfo.PostStream, ARequestInfo.PostStream.Size);
    Result := LStringStream.DataString;
  finally
    LStringStream.Free;
  end;
end;

function GetJsonString(const AObject: TJSONObject; const AName: string): string;
var
  LValue: TJSONValue;
begin
  Result := '';
  if AObject = nil then
    Exit;

  LValue := AObject.Values[AName];
  if LValue <> nil then
    Result := LValue.Value;
end;

function ParsePessoaJson(const AJson: string; const AIdPessoaFromRoute: Int64 = 0): TPessoaCadastroDTO;
var
  LJsonValue: TJSONValue;
  LObject: TJSONObject;
  LEndereco: TJSONObject;
  LEnderecoIntegracao: TJSONObject;
  LDateText: string;
begin
  Result := TPessoaCadastroDTO.Create;
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONObject) then
      raise Exception.Create('Payload JSON inválido.');

    LObject := TJSONObject(LJsonValue);
    if AIdPessoaFromRoute > 0 then
      Result.IdPessoa := AIdPessoaFromRoute
    else
      Result.IdPessoa := StrToInt64Def(GetJsonString(LObject, 'idPessoa'), 0);

    Result.FlNatureza := StrToIntDef(GetJsonString(LObject, 'flNatureza'), 0);
    Result.DsDocumento := GetJsonString(LObject, 'dsDocumento');
    Result.NmPrimeiro := GetJsonString(LObject, 'nmPrimeiro');
    Result.NmSegundo := GetJsonString(LObject, 'nmSegundo');
    LDateText := GetJsonString(LObject, 'dtRegistro');
    if LDateText <> '' then
      Result.DtRegistro := ISO8601ToDate(LDateText, False)
    else
      Result.DtRegistro := Date;

    if LObject.Values['endereco'] is TJSONObject then
    begin
      LEndereco := TJSONObject(LObject.Values['endereco']);
      Result.Endereco.IdEndereco := StrToInt64Def(GetJsonString(LEndereco, 'idEndereco'), 0);
      Result.Endereco.IdPessoa := Result.IdPessoa;
      Result.Endereco.DsCep := GetJsonString(LEndereco, 'dsCep');
    end;

    if LObject.Values['enderecoIntegracao'] is TJSONObject then
    begin
      LEnderecoIntegracao := TJSONObject(LObject.Values['enderecoIntegracao']);
      Result.EnderecoIntegracao.IdEndereco := StrToInt64Def(GetJsonString(LEnderecoIntegracao, 'idEndereco'), 0);
      Result.EnderecoIntegracao.DsUf := GetJsonString(LEnderecoIntegracao, 'dsUf');
      Result.EnderecoIntegracao.NmCidade := GetJsonString(LEnderecoIntegracao, 'nmCidade');
      Result.EnderecoIntegracao.NmBairro := GetJsonString(LEnderecoIntegracao, 'nmBairro');
      Result.EnderecoIntegracao.NmLogradouro := GetJsonString(LEnderecoIntegracao, 'nmLogradouro');
      Result.EnderecoIntegracao.DsComplemento := GetJsonString(LEnderecoIntegracao, 'dsComplemento');
    end;
  finally
    LJsonValue.Free;
  end;
end;

function ParsePessoasJson(const AJson: string): TObjectList<TPessoaCadastroDTO>;
var
  LJsonValue: TJSONValue;
  LArray: TJSONArray;
  I: Integer;
begin
  Result := TObjectList<TPessoaCadastroDTO>.Create(True);
  LJsonValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LJsonValue is TJSONArray) then
      raise Exception.Create('Payload JSON inválido para lote.');

    LArray := TJSONArray(LJsonValue);
    for I := 0 to LArray.Count - 1 do
      Result.Add(ParsePessoaJson(LArray.Items[I].ToJSON));
  finally
    LJsonValue.Free;
  end;
end;

function BuildPessoaFiltro(const ARequestInfo: TIdHTTPRequestInfo): TPessoaFiltroDTO;

  function ReadParam(const AName: string): string;
  begin
    Result := Trim(ARequestInfo.Params.Values[AName]);
  end;

begin
  Result := TPessoaFiltroDTO.Create;
  Result.FlNatureza := StrToIntDef(ReadParam('flNatureza'), -1);
  Result.DsDocumento := ReadParam('dsDocumento');
  Result.NmPrimeiro := ReadParam('nmPrimeiro');
  Result.NmSegundo := ReadParam('nmSegundo');
  Result.DsCep := ReadParam('dsCep');
  Result.DsUf := ReadParam('dsUf');
  Result.NmCidade := ReadParam('nmCidade');
  Result.NmBairro := ReadParam('nmBairro');
  Result.StatusIntegracao := ReadParam('statusIntegracao');
end;

procedure WriteJsonResponse(const AResponseInfo: TIdHTTPResponseInfo; const AStatusCode: Integer;
  const AContent: string);
begin
  AResponseInfo.ResponseNo := AStatusCode;
  AResponseInfo.ContentType := 'application/json; charset=utf-8';
  AResponseInfo.ContentText := AContent;
end;

{ TApiHttpServer }

constructor TApiHttpServer.Create;
begin
  inherited Create;
  FServer := TIdHTTPServer.Create(nil);
  FServer.OnCommandGet := HandleRequest;
  FServer.OnCommandOther := HandleRequest;
end;

destructor TApiHttpServer.Destroy;
begin
  Stop;
  FServer.Free;
  inherited;
end;

function TApiHttpServer.GetIsActive: Boolean;
begin
  Result := FServer.Active;
end;

procedure TApiHttpServer.Start;
begin
  if IsActive then
    Exit;

  FServer.DefaultPort := TAppContext.Config.ServerPort;
  FServer.Active := True;
end;

procedure TApiHttpServer.Stop;
begin
  if IsActive then
    FServer.Active := False;
end;

procedure TApiHttpServer.HandleRequest(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
var
  LParts: TArray<string>;
  LPessoaController: TPessoaController;
  LCepController: TCepController;
  LPessoa: TPessoaCadastroDTO;
  LPessoas: TObjectList<TPessoaCadastroDTO>;
  LFiltro: TPessoaFiltroDTO;
  LMethod: string;
begin
  try
    LMethod := UpperCase(ARequestInfo.Command);
    LParts := SplitPath(ARequestInfo.Document);

    if (Length(LParts) >= 2) and SameText(LParts[0], 'api') and SameText(LParts[1], 'pessoas') then
    begin
      LPessoaController := TPessoaController.Create;
      try
        if (LMethod = 'GET') and (Length(LParts) = 2) then
        begin
          LFiltro := BuildPessoaFiltro(ARequestInfo);
          try
            WriteJsonResponse(AResponseInfo, 200, LPessoaController.GetAll(LFiltro));
          finally
            LFiltro.Free;
          end;
        end
        else if (LMethod = 'GET') and (Length(LParts) = 3) then
          WriteJsonResponse(AResponseInfo, 200, LPessoaController.GetById(StrToInt64Def(LParts[2], 0)))
        else if (LMethod = 'POST') and (Length(LParts) = 3) and SameText(LParts[2], 'lote') then
        begin
          LPessoas := ParsePessoasJson(ReadRequestBody(ARequestInfo));
          try
            WriteJsonResponse(AResponseInfo, 200, LPessoaController.PostLote(LPessoas));
          finally
            LPessoas.Free;
          end;
        end
        else if (LMethod = 'POST') and (Length(LParts) = 3) and SameText(LParts[2], 'importacao-texto') then
          WriteJsonResponse(AResponseInfo, 200, LPessoaController.PostLoteTexto(ReadRequestBody(ARequestInfo)))
        else if (LMethod = 'POST') and (Length(LParts) = 2) then
        begin
          LPessoa := ParsePessoaJson(ReadRequestBody(ARequestInfo));
          try
            WriteJsonResponse(AResponseInfo, 200, LPessoaController.Post(LPessoa));
          finally
            LPessoa.Free;
          end;
        end
        else if (LMethod = 'PUT') and (Length(LParts) = 3) then
        begin
          LPessoa := ParsePessoaJson(ReadRequestBody(ARequestInfo), StrToInt64Def(LParts[2], 0));
          try
            WriteJsonResponse(AResponseInfo, 200, LPessoaController.Put(LPessoa));
          finally
            LPessoa.Free;
          end;
        end
        else if (LMethod = 'DELETE') and (Length(LParts) = 3) then
          WriteJsonResponse(AResponseInfo, 200, LPessoaController.Delete(StrToInt64Def(LParts[2], 0)))
        else
          WriteJsonResponse(AResponseInfo, 404, JsonError('Rota não encontrada.'));
      finally
        LPessoaController.Free;
      end;
      Exit;
    end;

    if (Length(LParts) >= 2) and SameText(LParts[0], 'api') and SameText(LParts[1], 'cep') then
    begin
      LCepController := TCepController.Create;
      try
        if (LMethod = 'GET') and (Length(LParts) = 3) then
          WriteJsonResponse(AResponseInfo, 200, LCepController.Consultar(LParts[2]))
        else if (LMethod = 'POST') and (Length(LParts) = 4) and SameText(LParts[2], 'pessoas') then
          WriteJsonResponse(AResponseInfo, 200, LCepController.AtualizarPessoaPorId(StrToInt64Def(LParts[3], 0)))
        else if (LMethod = 'POST') and (Length(LParts) = 3) and SameText(LParts[2], 'pendentes') then
          WriteJsonResponse(AResponseInfo, 200, LCepController.AtualizarPendentes)
        else
          WriteJsonResponse(AResponseInfo, 404, JsonError('Rota não encontrada.'));
      finally
        LCepController.Free;
      end;
      Exit;
    end;

    WriteJsonResponse(AResponseInfo, 404, JsonError('Rota não encontrada.'));
  except
    on E: Exception do
      WriteJsonResponse(AResponseInfo, 500, JsonError(E.Message));
  end;
end;

end.

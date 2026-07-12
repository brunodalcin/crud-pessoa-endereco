unit Infra.AppContext;

interface

uses
  Infra.DB,
  Infra.PessoaRepository,
  Infra.ViaCepService,
  System.Net.HttpClient;

type
  TAppContext = class
  private
    class var FConfig: TApiConfig;
    class var FDB: TInfraDB;
    class var FPessoaRepository: TPessoaRepository;
    class var FViaCepService: TViaCepService;
    class var FHttpClient: THttpClient;
    class function HttpClient: THTTPClient; static;
  public
    class procedure Initialize;
    class procedure Finalize;

    class function Config: TApiConfig;
    class function PessoaRepository: TPessoaRepository;
    class function ViaCepService: TViaCepService;
  end;

implementation

uses
  System.SysUtils;

function ResolveConfigFile: string;
var
  LBasePath: string;
begin
  LBasePath := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));

  Result := LBasePath + 'config.ini';
  if FileExists(Result) then
    Exit;

  Result := ExpandFileName(LBasePath + '..\..\config.ini');
  if FileExists(Result) then
    Exit;

  Result := ExpandFileName(LBasePath + '..\config.ini');
  if FileExists(Result) then
    Exit;

  raise Exception.Create('Arquivo config.ini nao encontrado nos caminhos esperados da API.');
end;

class function TAppContext.Config: TApiConfig;
begin
  Result := FConfig;
end;

class procedure TAppContext.Initialize;
begin
  if FDB <> nil then
    Exit;

  FConfig := TInfraDB.LoadConfig(ResolveConfigFile);
  FDB := TInfraDB.Create(FConfig);
  FDB.Open;
  FPessoaRepository := TPessoaRepository.Create(FDB.Connection);
  FViaCepService := TViaCepService.Create;

//  FHttpClient := THTTPClient.Create;
//  FHttpClient.ConnectionTimeout := 15000;
//  FHttpClient.ResponseTimeout := 30000;

//  FViaCepService := TViaCepService.Create(FHttpClient);

end;

class procedure TAppContext.Finalize;
begin
  FViaCepService.Free;
  FViaCepService := nil;
  FHttpClient.Free;
  FHttpClient := nil;
  FPessoaRepository.Free;
  FPessoaRepository := nil;
  FDB.Free;
  FDB := nil;
end;

class function TAppContext.PessoaRepository: TPessoaRepository;
begin
  if FPessoaRepository = nil then
    raise Exception.Create('Repositorio de pessoa não inicializado.');
  Result := FPessoaRepository;
end;

class function TAppContext.ViaCepService: TViaCepService;
begin
  if FViaCepService = nil then
    raise Exception.Create('Servico ViaCEP não inicializado.');
  Result := FViaCepService;
end;

class function TAppContext.HttpClient: THTTPClient;
begin
  Result := FHttpClient;
end;

end.

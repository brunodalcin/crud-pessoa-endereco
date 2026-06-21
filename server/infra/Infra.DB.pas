unit Infra.DB;

interface

uses
  FireDAC.Comp.Client,
  FireDAC.Phys.PG;


type
  TApiConfig = record
    DatabaseHost: string;
    DatabasePort: Integer;
    DatabaseName: string;
    DatabaseUser: string;
    DatabasePassword: string;
    ServerHost: string;
    ServerPort: Integer;
    BasePath: string;
  end;

  TInfraDB = class
  private
    FConfig: TApiConfig;
    FConnection: TFDConnection;
    FDllLink: TFDPhysPgDriverLink;
  public
    constructor Create(const AConfig: TApiConfig);
    destructor Destroy; override;

    class function LoadConfig(const AFileName: string): TApiConfig; static;
    procedure Open;
    procedure Close;

    property Config: TApiConfig read FConfig;
    property Connection: TFDConnection read FConnection;
  end;

implementation

uses
  System.IniFiles,
  System.SysUtils,
  FireDAC.Stan.Async,
  FireDAC.Stan.Def,
  FireDAC.Stan.Option,
  FireDAC.Phys,
  FireDAC.Phys.PGDef,
  FireDAC.DApt;

constructor TInfraDB.Create(const AConfig: TApiConfig);
var
  LBaseDir: string;
begin
  inherited Create;
  FConfig := AConfig;
  FDllLink := TFDPhysPgDriverLink.Create(nil);

  // mapear a dll pro firedac funcionar x64
  LBaseDir := ExtractFilePath(ParamStr(0));
  FDllLink.VendorLib := LBaseDir + 'libpq.dll';

  FConnection := TFDConnection.Create(nil);
  FConnection.LoginPrompt := False;
  FConnection.Params.Clear;
  FConnection.Params.DriverID := 'PG';
  FConnection.Params.Add('Server=' + FConfig.DatabaseHost);
  FConnection.Params.Add('Port=' + IntToStr(FConfig.DatabasePort));
  FConnection.Params.Add('Database=' + FConfig.DatabaseName);
  FConnection.Params.Add('User_Name=' + FConfig.DatabaseUser);
  FConnection.Params.Add('Password=' + FConfig.DatabasePassword);
  FConnection.ResourceOptions.SilentMode := True;
  // Keep reads outside long-lived transactions; write methods use explicit StartTransaction/Commit.
  FConnection.TxOptions.AutoStop := True;
  FConnection.TxOptions.AutoCommit := True;
end;

destructor TInfraDB.Destroy;
begin
  Close;
  FConnection.Free;
  FDllLink.Free;
  inherited;
end;

procedure TInfraDB.Close;
begin
  if FConnection.Connected then
    FConnection.Close;
end;

class function TInfraDB.LoadConfig(const AFileName: string): TApiConfig;
var
  LIni: TIniFile;
begin
  if not FileExists(AFileName) then
    raise Exception.CreateFmt('Arquivo de config não encontrado: %s', [AFileName]);

  LIni := TIniFile.Create(AFileName);
  try
    Result.DatabaseHost := LIni.ReadString('database', 'host', 'localhost');
    Result.DatabasePort := LIni.ReadInteger('database', 'port', 5432);
    Result.DatabaseName := LIni.ReadString('database', 'database', 'crud_pessoa_endereco');
    Result.DatabaseUser := LIni.ReadString('database', 'user', 'postgres');
    Result.DatabasePassword := LIni.ReadString('database', 'password', 'postgres');
    Result.ServerHost := LIni.ReadString('server', 'host', 'localhost');
    Result.ServerPort := LIni.ReadInteger('server', 'port', 9000);
    Result.BasePath := LIni.ReadString('server', 'base_path', '/api');
  finally
    LIni.Free;
  end;
end;

procedure TInfraDB.Open;
begin
  if not FConnection.Connected then
    FConnection.Open;
end;

end.

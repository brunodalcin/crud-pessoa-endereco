unit Client.ConfigService;

interface

type
  TClientConfig = record
    BaseUrl: string;
    TimeoutMs: Integer;
  end;

  TClientConfigService = class
  public
    class function Load: TClientConfig; static;
  end;

implementation

uses
  System.IniFiles,
  System.SysUtils;

class function TClientConfigService.Load: TClientConfig;
var
  LIni: TIniFile;
  LConfigPath: string;
begin
  LConfigPath := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'config.ini';
  if not FileExists(LConfigPath) then
    LConfigPath := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + '..\..\config.ini');

  LIni := TIniFile.Create(LConfigPath);
  try
    Result.BaseUrl := LIni.ReadString('api', 'baseurl', 'http://localhost:9000/api');
    Result.TimeoutMs := LIni.ReadInteger('api', 'timeout_ms', 30000);
  finally
    LIni.Free;
  end;
end;

end.

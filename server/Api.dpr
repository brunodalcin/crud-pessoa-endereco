program Api;

{$APPTYPE CONSOLE}

{$R *.res}

uses
  System.SysUtils,
  Winapi.Windows,
  PessoaCadastroDTO in '..\shared\dto\PessoaCadastroDTO.pas',
  EnderecoDTO in '..\shared\dto\EnderecoDTO.pas',
  EnderecoIntegracaoDTO in '..\shared\dto\EnderecoIntegracaoDTO.pas',
  Domain.PessoaService in 'domain\Domain.PessoaService.pas',
  Domain.CepService in 'domain\Domain.CepService.pas',
  Api.PessoaController in 'api\Api.PessoaController.pas',
  Api.CepController in 'api\Api.CepController.pas',
  Api.HttpServer in 'api\Api.HttpServer.pas',
  Infra.DB in 'infra\Infra.DB.pas',
  Infra.PessoaRepository in 'infra\Infra.PessoaRepository.pas',
  Infra.ViaCepService in 'infra\Infra.ViaCepService.pas',
  Infra.AppContext in 'infra\Infra.AppContext.pas';

var
  LServer: TApiHttpServer;
  LRunning: Boolean;

function ConsoleHandler(ACtrlType: DWORD): BOOL; stdcall;
begin
  case ACtrlType of
    CTRL_C_EVENT,
    CTRL_BREAK_EVENT,
    CTRL_CLOSE_EVENT,
    CTRL_LOGOFF_EVENT,
    CTRL_SHUTDOWN_EVENT:
      begin
        LRunning := False;
        Exit(True);
      end;
  end;

  Result := False;
end;

begin
  try
    TAppContext.Initialize;
    LServer := TApiHttpServer.Create;
    try
      LServer.Start;
      LRunning := True;
      SetConsoleCtrlHandler(@ConsoleHandler, True);
      Writeln(Format('API ativa em http://%s:%d%s',
        [TAppContext.Config.ServerHost, TAppContext.Config.ServerPort, TAppContext.Config.BasePath]));
      Writeln('Pressione Ctrl+C para encerrar.');

      while LRunning do
        Sleep(250);
    finally
      SetConsoleCtrlHandler(@ConsoleHandler, False);
      LServer.Free;
      TAppContext.Finalize;
    end;
  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.

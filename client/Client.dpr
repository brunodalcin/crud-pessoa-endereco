program Client;

uses
  Vcl.Forms,
  UFrmPrincipal in 'ui\UFrmPrincipal.pas' {FrmPrincipal},
  UFrmCadPessoa in 'ui\UFrmCadPessoa.pas' {FrmCadPessoa},
  UFrmNavPessoa in 'ui\UFrmNavPessoa.pas' {FrmNavPessoa},
  UFrmImportacaoLote in 'ui\UFrmImportacaoLote.pas' {FrmImportacaoLote},
  Client.CepService in 'services\Client.CepService.pas',
  Client.ConfigService in 'services\Client.ConfigService.pas',
  Client.ImportacaoLoteService in 'services\Client.ImportacaoLoteService.pas',
  Client.PessoaService in 'services\Client.PessoaService.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TFrmPrincipal, FrmPrincipal);
  Application.Run;
end.

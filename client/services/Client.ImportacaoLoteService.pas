unit Client.ImportacaoLoteService;

interface

uses
  System.Classes;

type
  IClientImportacaoLoteService = interface
    ['{AB8555B2-1A61-4130-B25A-170E9D82FF06}']
    function ImportarTexto(const ALinhas: TStrings): Integer;
  end;

  TImportacaoLoteServices = class
  strict private
    class var FSingleton: IClientImportacaoLoteService;
  public
    class function Current: IClientImportacaoLoteService; static;
  end;

implementation

uses
  System.SysUtils,
  Client.PessoaService;

type
  TClientImportacaoLoteService = class(TInterfacedObject, IClientImportacaoLoteService)
  public
    function ImportarTexto(const ALinhas: TStrings): Integer;
  end;

class function TImportacaoLoteServices.Current: IClientImportacaoLoteService;
begin
  if FSingleton = nil then
    FSingleton := TClientImportacaoLoteService.Create;

  Result := FSingleton;
end;

function TClientImportacaoLoteService.ImportarTexto(const ALinhas: TStrings): Integer;
begin
  Result := 0;
  if ALinhas = nil then
    Exit;

  Result := TPessoaServices.Current.ImportarLoteTexto(ALinhas.Text);
end;

end.

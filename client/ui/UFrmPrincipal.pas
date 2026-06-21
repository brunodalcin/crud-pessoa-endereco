unit UFrmPrincipal;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Error, FireDAC.UI.Intf,
  FireDAC.Phys.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool, FireDAC.Stan.Async,
  FireDAC.Phys, FireDAC.VCLUI.Wait, Data.DB, FireDAC.Comp.Client;

type
  TFrmPrincipal = class(TForm)
    pnlConteudo: TPanel;
    lblTitulo: TLabel;
    lblSubtitulo: TLabel;
    btnCadastroPessoa: TButton;
    btnSair: TButton;
    procedure btnCadastroPessoaClick(Sender: TObject);
    procedure btnSairClick(Sender: TObject);
  private
  public
  end;

var
  FrmPrincipal: TFrmPrincipal;

implementation

uses
  UFrmNavPessoa;

{$R *.dfm}

procedure TFrmPrincipal.btnCadastroPessoaClick(Sender: TObject);
begin
  with TFrmNavPessoa.Create(Self) do
    try
      ShowModal;
    finally
      Free;
    end;
end;

procedure TFrmPrincipal.btnSairClick(Sender: TObject);
begin
  Close;
end;

end.

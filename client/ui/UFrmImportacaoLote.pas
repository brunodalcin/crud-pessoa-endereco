unit UFrmImportacaoLote;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.ComCtrls;

type
  TFrmImportacaoLote = class(TForm)
    pnlConteudo: TPanel;
    lblInstrucoes: TLabel;
    memRegistros: TMemo;
    pnlAcoes: TPanel;
    btnImportar: TButton;
    btnFechar: TButton;
    btnCarregarArquivo: TButton;
    btnCarregarExemplo: TButton;
    pbImportacao: TProgressBar;
    lblStatus: TLabel;
    dlgAbrirArquivo: TOpenDialog;
    procedure FormCreate(Sender: TObject);
    procedure btnCarregarExemploClick(Sender: TObject);
    procedure btnFecharClick(Sender: TObject);
    procedure btnImportarClick(Sender: TObject);
    procedure btnCarregarArquivoClick(Sender: TObject);
  private
    FArquivoImportacao: string;
    procedure AlternarEstadoProcessamento(const AProcessando: Boolean);
    function CarregarLinhasParaImportacao: TStringList;
    procedure AtualizarStatusFonte(const AQuantidadeLinhas: Integer);
  public
  end;

var
  FrmImportacaoLote: TFrmImportacaoLote;

implementation

uses
  System.Threading,
  Client.ImportacaoLoteService;

{$R *.dfm}

procedure TFrmImportacaoLote.AlternarEstadoProcessamento(
  const AProcessando: Boolean);
begin
  btnImportar.Enabled := not AProcessando;
  btnCarregarArquivo.Enabled := not AProcessando;
  btnCarregarExemplo.Enabled := not AProcessando;
  if AProcessando then
  begin
    pbImportacao.Style := pbstMarquee;
    pbImportacao.Position := 0;
  end
  else
    pbImportacao.Style := pbstNormal;
end;

procedure TFrmImportacaoLote.AtualizarStatusFonte(const AQuantidadeLinhas: Integer);
begin
  if FArquivoImportacao <> '' then
    lblStatus.Caption := Format('Arquivo carregado: %s | %d linha(s) pronta(s) para importacao.',
      [ExtractFileName(FArquivoImportacao), AQuantidadeLinhas])
  else
    lblStatus.Caption := Format('%d linha(s) pronta(s) para importacao via area de texto.',
      [AQuantidadeLinhas]);
end;

function TFrmImportacaoLote.CarregarLinhasParaImportacao: TStringList;
begin
  Result := TStringList.Create;
  try
    if FArquivoImportacao <> '' then
      Result.LoadFromFile(FArquivoImportacao, TEncoding.UTF8)
    else
      Result.Assign(memRegistros.Lines);

    if Result.Count = 0 then
      raise Exception.Create('Nenhum registro encontrado para importar.');
  except
    Result.Free;
    raise;
  end;
end;

procedure TFrmImportacaoLote.btnCarregarArquivoClick(Sender: TObject);
var
  LLinhas: TStringList;
begin
  if not dlgAbrirArquivo.Execute then
    Exit;

  LLinhas := TStringList.Create;
  try
    LLinhas.LoadFromFile(dlgAbrirArquivo.FileName, TEncoding.UTF8);
    FArquivoImportacao := dlgAbrirArquivo.FileName;
    memRegistros.Clear;
    if LLinhas.Count > 0 then
      memRegistros.Lines.Add(Format('Arquivo selecionado: %s', [ExtractFileName(FArquivoImportacao)]));
    memRegistros.Lines.Add(Format('Total de linhas carregadas: %d', [LLinhas.Count]));
    AtualizarStatusFonte(LLinhas.Count);
  finally
    LLinhas.Free;
  end;
end;

procedure TFrmImportacaoLote.btnCarregarExemploClick(Sender: TObject);
begin
  FArquivoImportacao := '';
  memRegistros.Lines.Text :=
    '0;12345678901;Maria;Oliveira;01001000' + sLineBreak +
    '1;99887766000110;Mercado;Central;20040002';
  AtualizarStatusFonte(memRegistros.Lines.Count);
end;

procedure TFrmImportacaoLote.btnFecharClick(Sender: TObject);
begin
  Close;
end;

procedure TFrmImportacaoLote.btnImportarClick(Sender: TObject);
var
  LLinhas: TStringList;
begin
  if (FArquivoImportacao = '') and (Trim(memRegistros.Lines.Text) = '') then
    raise Exception.Create('Informe ao menos um registro para importar.');

  LLinhas := CarregarLinhasParaImportacao;
  AlternarEstadoProcessamento(True);
  lblStatus.Caption := Format('Processando importacao em lote... %d linha(s) carregada(s).', [LLinhas.Count]);

  TTask.Run(
    procedure
    var
      LQuantidade: Integer;
      LErro: string;
    begin
      LErro := '';
      try
        LQuantidade := TImportacaoLoteServices.Current.ImportarTexto(LLinhas);
        TThread.Queue(nil,
          procedure
          begin
            AlternarEstadoProcessamento(False);
            pbImportacao.Position := pbImportacao.Max;
            lblStatus.Caption := Format('%d registro(s) importado(s) com sucesso.', [LQuantidade]);
            ModalResult := mrOk;
          end);
      except
        on E: Exception do
        begin
          LErro := E.Message;
          TThread.Queue(nil,
            procedure
            begin
              AlternarEstadoProcessamento(False);
              lblStatus.Caption := LErro;
            end);
        end;
      end;

      LLinhas.Free;
    end);
end;

procedure TFrmImportacaoLote.FormCreate(Sender: TObject);
begin
  FArquivoImportacao := '';
  pbImportacao.Min := 0;
  pbImportacao.Max := 100;
  pbImportacao.Position := 0;
  dlgAbrirArquivo.Filter := 'Arquivos texto|*.txt;*.csv|Todos os arquivos|*.*';
  dlgAbrirArquivo.Options := [ofFileMustExist, ofPathMustExist, ofEnableSizing];
  lblStatus.Caption := 'Carregue um arquivo .txt/.csv para importar clientes.';
end;

end.

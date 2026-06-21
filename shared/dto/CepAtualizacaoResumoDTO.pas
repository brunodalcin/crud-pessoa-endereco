unit CepAtualizacaoResumoDTO;

interface

type
  TCepAtualizacaoResumoDTO = class
  private
    FTotal: Integer;
    FProcessados: Integer;
    FAtualizados: Integer;
    FFalhas: Integer;
    FMensagem: string;
  public
    property Total: Integer read FTotal write FTotal;
    property Processados: Integer read FProcessados write FProcessados;
    property Atualizados: Integer read FAtualizados write FAtualizados;
    property Falhas: Integer read FFalhas write FFalhas;
    property Mensagem: string read FMensagem write FMensagem;
  end;

implementation

end.

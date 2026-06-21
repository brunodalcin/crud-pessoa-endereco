unit PessoaFiltroDTO;

interface

type
  TPessoaFiltroDTO = class
  private
    FFlNatureza: Integer;
    FDsDocumento: string;
    FNmPrimeiro: string;
    FNmSegundo: string;
    FDsCep: string;
    FDsUf: string;
    FNmCidade: string;
    FNmBairro: string;
    FStatusIntegracao: string;
  public
    constructor Create;

    property FlNatureza: Integer read FFlNatureza write FFlNatureza;
    property DsDocumento: string read FDsDocumento write FDsDocumento;
    property NmPrimeiro: string read FNmPrimeiro write FNmPrimeiro;
    property NmSegundo: string read FNmSegundo write FNmSegundo;
    property DsCep: string read FDsCep write FDsCep;
    property DsUf: string read FDsUf write FDsUf;
    property NmCidade: string read FNmCidade write FNmCidade;
    property NmBairro: string read FNmBairro write FNmBairro;
    property StatusIntegracao: string read FStatusIntegracao write FStatusIntegracao;
  end;

implementation

constructor TPessoaFiltroDTO.Create;
begin
  inherited Create;
  FFlNatureza := -1;
end;

end.

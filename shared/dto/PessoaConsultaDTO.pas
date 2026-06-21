unit PessoaConsultaDTO;

interface

uses
  PessoaCadastroDTO;

type
  TPessoaConsultaDTO = class
  private
    FIdPessoa: Int64;
    FFlNatureza: SmallInt;
    FDsDocumento: string;
    FNmPrimeiro: string;
    FNmSegundo: string;
    FDtRegistro: TDate;
    FIdEndereco: Int64;
    FDsCep: string;
    FDsUf: string;
    FNmCidade: string;
    FNmBairro: string;
    FNmLogradouro: string;
    FDsComplemento: string;
    FStatusIntegracao: string;
  public
    procedure AssignFromCadastro(const APessoa: TPessoaCadastroDTO);

    property IdPessoa: Int64 read FIdPessoa write FIdPessoa;
    property FlNatureza: SmallInt read FFlNatureza write FFlNatureza;
    property DsDocumento: string read FDsDocumento write FDsDocumento;
    property NmPrimeiro: string read FNmPrimeiro write FNmPrimeiro;
    property NmSegundo: string read FNmSegundo write FNmSegundo;
    property DtRegistro: TDate read FDtRegistro write FDtRegistro;
    property IdEndereco: Int64 read FIdEndereco write FIdEndereco;
    property DsCep: string read FDsCep write FDsCep;
    property DsUf: string read FDsUf write FDsUf;
    property NmCidade: string read FNmCidade write FNmCidade;
    property NmBairro: string read FNmBairro write FNmBairro;
    property NmLogradouro: string read FNmLogradouro write FNmLogradouro;
    property DsComplemento: string read FDsComplemento write FDsComplemento;
    property StatusIntegracao: string read FStatusIntegracao write FStatusIntegracao;
  end;

implementation

uses
  System.SysUtils;

procedure TPessoaConsultaDTO.AssignFromCadastro(const APessoa: TPessoaCadastroDTO);
begin
  if APessoa = nil then
    Exit;

  FIdPessoa := APessoa.IdPessoa;
  FFlNatureza := APessoa.FlNatureza;
  FDsDocumento := APessoa.DsDocumento;
  FNmPrimeiro := APessoa.NmPrimeiro;
  FNmSegundo := APessoa.NmSegundo;
  FDtRegistro := APessoa.DtRegistro;
  FIdEndereco := APessoa.Endereco.IdEndereco;
  FDsCep := APessoa.Endereco.DsCep;
  FDsUf := APessoa.EnderecoIntegracao.DsUf;
  FNmCidade := APessoa.EnderecoIntegracao.NmCidade;
  FNmBairro := APessoa.EnderecoIntegracao.NmBairro;
  FNmLogradouro := APessoa.EnderecoIntegracao.NmLogradouro;
  FDsComplemento := APessoa.EnderecoIntegracao.DsComplemento;

  if Trim(FNmCidade) <> '' then
    FStatusIntegracao := 'Integrado'
  else
    FStatusIntegracao := 'Pendente';
end;

end.

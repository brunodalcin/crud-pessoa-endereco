unit PessoaCadastroDTO;

interface

uses
  System.SysUtils,
  EnderecoDTO,
  EnderecoIntegracaoDTO;

type
  TPessoaCadastroDTO = class
  private
    FIdPessoa: Int64;
    FFlNatureza: SmallInt;
    FDsDocumento: string;
    FNmPrimeiro: string;
    FNmSegundo: string;
    FDtRegistro: TDate;
    FEndereco: TEnderecoDTO;
    FEnderecoIntegracao: TEnderecoIntegracaoDTO;
    function EscapeJson(const AValue: string): string;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Assign(const ASource: TPessoaCadastroDTO);
    function Clone: TPessoaCadastroDTO;
    function ToJson: string;

    property IdPessoa: Int64 read FIdPessoa write FIdPessoa;
    property FlNatureza: SmallInt read FFlNatureza write FFlNatureza;
    property DsDocumento: string read FDsDocumento write FDsDocumento;
    property NmPrimeiro: string read FNmPrimeiro write FNmPrimeiro;
    property NmSegundo: string read FNmSegundo write FNmSegundo;
    property DtRegistro: TDate read FDtRegistro write FDtRegistro;
    property Endereco: TEnderecoDTO read FEndereco write FEndereco;
    property EnderecoIntegracao: TEnderecoIntegracaoDTO read FEnderecoIntegracao write FEnderecoIntegracao;
  end;

implementation

{ TPessoaCadastroDTO }

constructor TPessoaCadastroDTO.Create;
begin
  inherited Create;
  FEndereco := TEnderecoDTO.Create;
  FEnderecoIntegracao := TEnderecoIntegracaoDTO.Create;
end;

destructor TPessoaCadastroDTO.Destroy;
begin
  FEnderecoIntegracao.Free;
  FEndereco.Free;
  inherited;
end;

procedure TPessoaCadastroDTO.Assign(const ASource: TPessoaCadastroDTO);
begin
  if ASource = nil then
    Exit;

  FIdPessoa := ASource.IdPessoa;
  FFlNatureza := ASource.FlNatureza;
  FDsDocumento := ASource.DsDocumento;
  FNmPrimeiro := ASource.NmPrimeiro;
  FNmSegundo := ASource.NmSegundo;
  FDtRegistro := ASource.DtRegistro;
  FEndereco.Assign(ASource.Endereco);
  FEnderecoIntegracao.Assign(ASource.EnderecoIntegracao);
end;

function TPessoaCadastroDTO.Clone: TPessoaCadastroDTO;
begin
  Result := TPessoaCadastroDTO.Create;
  Result.Assign(Self);
end;

function TPessoaCadastroDTO.EscapeJson(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

function TPessoaCadastroDTO.ToJson: string;
begin
  Result := Format(
    '{"idPessoa":%d,"flNatureza":%d,"dsDocumento":"%s",' +
    '"nmPrimeiro":"%s","nmSegundo":"%s",' +
    '"dtRegistro":"%s",' +
    '"endereco":%s,' +
    '"enderecoIntegracao":%s}',
    [
      IdPessoa,
      FlNatureza,
      EscapeJson(DsDocumento),
      EscapeJson(NmPrimeiro),
      EscapeJson(NmSegundo),
      FormatDateTime('yyyy-mm-dd', DtRegistro),
      Endereco.ToJson,
      EnderecoIntegracao.ToJson
    ]
  );
end;

end.

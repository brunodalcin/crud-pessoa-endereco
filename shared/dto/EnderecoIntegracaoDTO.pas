unit EnderecoIntegracaoDTO;

interface

type
  TEnderecoIntegracaoDTO = class
  private
    FIdEndereco: Int64;
    FDsUf: string;
    FNmCidade: string;
    FNmBairro: string;
    FNmLogradouro: string;
    FDsComplemento: string;
    function JsonEscape(const AValue: string): string;
  public
    function ToJson: string;
    procedure Assign(const ASource: TEnderecoIntegracaoDTO);
    function Clone: TEnderecoIntegracaoDTO;

    property IdEndereco: Int64 read FIdEndereco write FIdEndereco;
    property DsUf: string read FDsUf write FDsUf;
    property NmCidade: string read FNmCidade write FNmCidade;
    property NmBairro: string read FNmBairro write FNmBairro;
    property NmLogradouro: string read FNmLogradouro write FNmLogradouro;
    property DsComplemento: string read FDsComplemento write FDsComplemento;
  end;

implementation

uses
  System.SysUtils;

{ TEnderecoIntegracaoDTO }

procedure TEnderecoIntegracaoDTO.Assign(const ASource: TEnderecoIntegracaoDTO);
begin
  if ASource = nil then
    Exit;

  FIdEndereco := ASource.IdEndereco;
  FDsUf := ASource.DsUf;
  FNmCidade := ASource.NmCidade;
  FNmBairro := ASource.NmBairro;
  FNmLogradouro := ASource.NmLogradouro;
  FDsComplemento := ASource.DsComplemento;
end;

function TEnderecoIntegracaoDTO.Clone: TEnderecoIntegracaoDTO;
begin
  Result := TEnderecoIntegracaoDTO.Create;
  Result.Assign(Self);
end;

function TEnderecoIntegracaoDTO.JsonEscape(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

function TEnderecoIntegracaoDTO.ToJson: string;
begin
  Result := Format(
    '{"idEndereco":%d,"dsUf":"%s","nmCidade":"%s","nmBairro":"%s","nmLogradouro":"%s","dsComplemento":"%s"}',
    [
      FIdEndereco,
      JsonEscape(FDsUf),
      JsonEscape(FNmCidade),
      JsonEscape(FNmBairro),
      JsonEscape(FNmLogradouro),
      JsonEscape(FDsComplemento)
    ]
  );
end;

end.

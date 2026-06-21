unit EnderecoDTO;

interface

type
  TEnderecoDTO = class
  private
    FIdEndereco: Int64;
    FIdPessoa: Int64;
    FDsCep: string;
    function EscapeJson(const AValue: string): string;
  public
    function ToJson: string;
    procedure Assign(const ASource: TEnderecoDTO);
    function Clone: TEnderecoDTO;

    property IdEndereco: Int64 read FIdEndereco write FIdEndereco;
    property IdPessoa: Int64 read FIdPessoa write FIdPessoa;
    property DsCep: string read FDsCep write FDsCep;
  end;

implementation

uses
  System.SysUtils;

{ TEnderecoDTO }

procedure TEnderecoDTO.Assign(const ASource: TEnderecoDTO);
begin
  if ASource = nil then
    Exit;

  FIdEndereco := ASource.IdEndereco;
  FIdPessoa := ASource.IdPessoa;
  FDsCep := ASource.DsCep;
end;

function TEnderecoDTO.Clone: TEnderecoDTO;
begin
  Result := TEnderecoDTO.Create;
  Result.Assign(Self);
end;

function TEnderecoDTO.EscapeJson(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

function TEnderecoDTO.ToJson: string;
begin
  Result := Format(
    '{"idEndereco":%d,"idPessoa":%d,"dsCep":"%s"}',
    [
      IdEndereco,
      IdPessoa,
      EscapeJson(DsCep)
    ]
  );
end;

end.

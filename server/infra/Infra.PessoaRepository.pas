unit Infra.PessoaRepository;

interface

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  FireDac.Stan.Param,
  Data.DB,
  EnderecoDTO,
  EnderecoIntegracaoDTO,
  PessoaCadastroDTO,
  PessoaFiltroDTO;

type
  TPessoaRepository = class
  private
    FConnection: TFDConnection;
    function NewQuery: TFDQuery;
    function CreateBaseListQuery: string;
    procedure ClearIntegracaoData(const APessoa: TPessoaCadastroDTO);
    procedure PersistNewPessoa(const APessoa: TPessoaCadastroDTO; const AQuery: TFDQuery);
    procedure PersistNewPessoaPrepared(const APessoa: TPessoaCadastroDTO;
      const APessoaQuery, AEnderecoQuery, AIntegracaoDeleteQuery,
      AIntegracaoUpsertQuery: TFDQuery);
    procedure FillPessoaFromQuery(const AQuery: TFDQuery; const APessoa: TPessoaCadastroDTO);
    procedure SaveIntegracao(const APessoa: TPessoaCadastroDTO; const AQuery: TFDQuery);
  public
    constructor Create(const AConnection: TFDConnection);

    function Add(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    function AddRange(const APessoas: TObjectList<TPessoaCadastroDTO>): Integer;
    function Update(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
    function GetById(const AIdPessoa: Int64): TPessoaCadastroDTO;
    function ListEnderecosPendentesCep: TObjectList<TEnderecoDTO>;
    function ListAll: TObjectList<TPessoaCadastroDTO>;
    function ListByFiltro(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaCadastroDTO>;
    function ListIdsPendentesCep: TList<Int64>;
    procedure SaveIntegracaoByEndereco(const AIdEndereco: Int64;
      const AIntegracao: TEnderecoIntegracaoDTO);
    procedure Delete(const AIdPessoa: Int64);
  end;

implementation

uses
  System.SysUtils;

constructor TPessoaRepository.Create(const AConnection: TFDConnection);
begin
  inherited Create;
  FConnection := AConnection;
end;

function TPessoaRepository.NewQuery: TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  Result.Connection := FConnection;
end;

function TPessoaRepository.CreateBaseListQuery: string;
begin
  Result :=
    'select p.idpessoa, p.flnatureza, p.dsdocumento, p.nmprimeiro, p.nmsegundo, p.dtregistro, ' +
    'e.idendereco, e.dscep, i.dsuf, i.nmcidade, i.nmbairro, i.nmlogradouro, i.dscomplemento ' +
    'from pessoa p inner join endereco e on e.idpessoa = p.idpessoa ' +
    'left join endereco_integracao i on i.idendereco = e.idendereco';
end;

procedure TPessoaRepository.ClearIntegracaoData(const APessoa: TPessoaCadastroDTO);
begin
  if (APessoa = nil) or (APessoa.EnderecoIntegracao = nil) then
    Exit;

  APessoa.EnderecoIntegracao.DsUf := '';
  APessoa.EnderecoIntegracao.NmCidade := '';
  APessoa.EnderecoIntegracao.NmBairro := '';
  APessoa.EnderecoIntegracao.NmLogradouro := '';
  APessoa.EnderecoIntegracao.DsComplemento := '';
end;

procedure TPessoaRepository.PersistNewPessoa(const APessoa: TPessoaCadastroDTO;
  const AQuery: TFDQuery);
begin
  AQuery.SQL.Text :=
    'insert into pessoa (flnatureza, dsdocumento, nmprimeiro, nmsegundo, dtregistro) ' +
    'values (:flnatureza, :dsdocumento, :nmprimeiro, :nmsegundo, :dtregistro) returning idpessoa';
  AQuery.ParamByName('flnatureza').AsSmallInt := APessoa.FlNatureza;
  AQuery.ParamByName('dsdocumento').AsString := APessoa.DsDocumento;
  AQuery.ParamByName('nmprimeiro').AsString := APessoa.NmPrimeiro;
  AQuery.ParamByName('nmsegundo').AsString := APessoa.NmSegundo;
  AQuery.ParamByName('dtregistro').AsDate := APessoa.DtRegistro;
  AQuery.Open;
  APessoa.IdPessoa := AQuery.Fields[0].AsLargeInt;
  AQuery.Close;

  AQuery.SQL.Text :=
    'insert into endereco (idpessoa, dscep) values (:idpessoa, :dscep) returning idendereco';
  AQuery.ParamByName('idpessoa').AsLargeInt := APessoa.IdPessoa;
  AQuery.ParamByName('dscep').AsString := APessoa.Endereco.DsCep;
  AQuery.Open;
  APessoa.Endereco.IdEndereco := AQuery.Fields[0].AsLargeInt;
  APessoa.Endereco.IdPessoa := APessoa.IdPessoa;
  APessoa.EnderecoIntegracao.IdEndereco := APessoa.Endereco.IdEndereco;
  AQuery.Close;

  SaveIntegracao(APessoa, AQuery);
end;

procedure TPessoaRepository.PersistNewPessoaPrepared(const APessoa: TPessoaCadastroDTO;
  const APessoaQuery, AEnderecoQuery, AIntegracaoDeleteQuery,
  AIntegracaoUpsertQuery: TFDQuery);
var
  LHasIntegracao: Boolean;
begin
  APessoaQuery.ParamByName('flnatureza').AsSmallInt := APessoa.FlNatureza;
  APessoaQuery.ParamByName('dsdocumento').AsString := APessoa.DsDocumento;
  APessoaQuery.ParamByName('nmprimeiro').AsString := APessoa.NmPrimeiro;
  APessoaQuery.ParamByName('nmsegundo').AsString := APessoa.NmSegundo;
  APessoaQuery.ParamByName('dtregistro').AsDate := APessoa.DtRegistro;
  APessoaQuery.Open;
  APessoa.IdPessoa := APessoaQuery.Fields[0].AsLargeInt;
  APessoaQuery.Close;

  AEnderecoQuery.ParamByName('idpessoa').AsLargeInt := APessoa.IdPessoa;
  AEnderecoQuery.ParamByName('dscep').AsString := APessoa.Endereco.DsCep;
  AEnderecoQuery.Open;
  APessoa.Endereco.IdEndereco := AEnderecoQuery.Fields[0].AsLargeInt;
  APessoa.Endereco.IdPessoa := APessoa.IdPessoa;
  APessoa.EnderecoIntegracao.IdEndereco := APessoa.Endereco.IdEndereco;
  AEnderecoQuery.Close;

  LHasIntegracao :=
    (Trim(APessoa.EnderecoIntegracao.DsUf) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmCidade) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmBairro) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmLogradouro) <> '') or
    (Trim(APessoa.EnderecoIntegracao.DsComplemento) <> '');

  if not LHasIntegracao then
  begin
    AIntegracaoDeleteQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
    AIntegracaoDeleteQuery.ExecSQL;
    Exit;
  end;

  AIntegracaoUpsertQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
  AIntegracaoUpsertQuery.ParamByName('dsuf').AsString := APessoa.EnderecoIntegracao.DsUf;
  AIntegracaoUpsertQuery.ParamByName('nmcidade').AsString := APessoa.EnderecoIntegracao.NmCidade;
  AIntegracaoUpsertQuery.ParamByName('nmbairro').AsString := APessoa.EnderecoIntegracao.NmBairro;
  AIntegracaoUpsertQuery.ParamByName('nmlogradouro').AsString := APessoa.EnderecoIntegracao.NmLogradouro;
  AIntegracaoUpsertQuery.ParamByName('dscomplemento').AsString := APessoa.EnderecoIntegracao.DsComplemento;
  AIntegracaoUpsertQuery.ExecSQL;
end;

procedure TPessoaRepository.FillPessoaFromQuery(const AQuery: TFDQuery;
  const APessoa: TPessoaCadastroDTO);
begin
  APessoa.IdPessoa := AQuery.FieldByName('idpessoa').AsLargeInt;
  APessoa.FlNatureza := AQuery.FieldByName('flnatureza').AsInteger;
  APessoa.DsDocumento := AQuery.FieldByName('dsdocumento').AsString;
  APessoa.NmPrimeiro := AQuery.FieldByName('nmprimeiro').AsString;
  APessoa.NmSegundo := AQuery.FieldByName('nmsegundo').AsString;
  APessoa.DtRegistro := AQuery.FieldByName('dtregistro').AsDateTime;
  APessoa.Endereco.IdEndereco := AQuery.FieldByName('idendereco').AsLargeInt;
  APessoa.Endereco.IdPessoa := APessoa.IdPessoa;
  APessoa.Endereco.DsCep := AQuery.FieldByName('dscep').AsString;
  APessoa.EnderecoIntegracao.IdEndereco := APessoa.Endereco.IdEndereco;
  APessoa.EnderecoIntegracao.DsUf := AQuery.FieldByName('dsuf').AsString;
  APessoa.EnderecoIntegracao.NmCidade := AQuery.FieldByName('nmcidade').AsString;
  APessoa.EnderecoIntegracao.NmBairro := AQuery.FieldByName('nmbairro').AsString;
  APessoa.EnderecoIntegracao.NmLogradouro := AQuery.FieldByName('nmlogradouro').AsString;
  APessoa.EnderecoIntegracao.DsComplemento := AQuery.FieldByName('dscomplemento').AsString;
end;

procedure TPessoaRepository.SaveIntegracao(const APessoa: TPessoaCadastroDTO;
  const AQuery: TFDQuery);
var
  LHasIntegracao: Boolean;
begin
  LHasIntegracao :=
    (Trim(APessoa.EnderecoIntegracao.DsUf) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmCidade) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmBairro) <> '') or
    (Trim(APessoa.EnderecoIntegracao.NmLogradouro) <> '') or
    (Trim(APessoa.EnderecoIntegracao.DsComplemento) <> '');

  if not LHasIntegracao then
  begin
    AQuery.SQL.Text := 'delete from endereco_integracao where idendereco = :idendereco';
    AQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
    AQuery.ExecSQL;
    Exit;
  end;

  AQuery.SQL.Text :=
    'insert into endereco_integracao (idendereco, dsuf, nmcidade, nmbairro, nmlogradouro, dscomplemento) ' +
    'values (:idendereco, :dsuf, :nmcidade, :nmbairro, :nmlogradouro, :dscomplemento) ' +
    'on conflict (idendereco) do update set dsuf = excluded.dsuf, nmcidade = excluded.nmcidade, ' +
    'nmbairro = excluded.nmbairro, nmlogradouro = excluded.nmlogradouro, dscomplemento = excluded.dscomplemento';
  AQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
  AQuery.ParamByName('dsuf').AsString := APessoa.EnderecoIntegracao.DsUf;
  AQuery.ParamByName('nmcidade').AsString := APessoa.EnderecoIntegracao.NmCidade;
  AQuery.ParamByName('nmbairro').AsString := APessoa.EnderecoIntegracao.NmBairro;
  AQuery.ParamByName('nmlogradouro').AsString := APessoa.EnderecoIntegracao.NmLogradouro;
  AQuery.ParamByName('dscomplemento').AsString := APessoa.EnderecoIntegracao.DsComplemento;
  AQuery.ExecSQL;
end;

function TPessoaRepository.Add(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
var
  LQuery: TFDQuery;
begin
  LQuery := NewQuery;
  try
    FConnection.StartTransaction;
    try
      PersistNewPessoa(APessoa, LQuery);
      FConnection.Commit;
    except
      FConnection.Rollback;
      raise;
    end;

    Result := APessoa.Clone;
  finally
    LQuery.Free;
  end;
end;

function TPessoaRepository.AddRange(const APessoas: TObjectList<TPessoaCadastroDTO>): Integer;
var
  LPessoaQuery: TFDQuery;
  LEnderecoQuery: TFDQuery;
  LIntegracaoDeleteQuery: TFDQuery;
  LIntegracaoUpsertQuery: TFDQuery;
  LPessoa: TPessoaCadastroDTO;
begin
  Result := 0;
  if (APessoas = nil) or (APessoas.Count = 0) then
    Exit;

  LPessoaQuery := NewQuery;
  LEnderecoQuery := NewQuery;
  LIntegracaoDeleteQuery := NewQuery;
  LIntegracaoUpsertQuery := NewQuery;
  try
    LPessoaQuery.SQL.Text :=
      'insert into pessoa (flnatureza, dsdocumento, nmprimeiro, nmsegundo, dtregistro) ' +
      'values (:flnatureza, :dsdocumento, :nmprimeiro, :nmsegundo, :dtregistro) returning idpessoa';
    LPessoaQuery.ParamByName('flnatureza').DataType := ftSmallint;
    LPessoaQuery.ParamByName('dsdocumento').DataType := ftString;
    LPessoaQuery.ParamByName('nmprimeiro').DataType := ftString;
    LPessoaQuery.ParamByName('nmsegundo').DataType := ftString;
    LPessoaQuery.ParamByName('dtregistro').DataType := ftDate;
    LPessoaQuery.Prepare;

    LEnderecoQuery.SQL.Text :=
      'insert into endereco (idpessoa, dscep) values (:idpessoa, :dscep) returning idendereco';
    LEnderecoQuery.ParamByName('idpessoa').DataType := ftLargeint;
    LEnderecoQuery.ParamByName('dscep').DataType := ftString;
    LEnderecoQuery.Prepare;

    LIntegracaoDeleteQuery.SQL.Text :=
      'delete from endereco_integracao where idendereco = :idendereco';
    LIntegracaoDeleteQuery.ParamByName('idendereco').DataType := ftLargeint;
    LIntegracaoDeleteQuery.Prepare;

    LIntegracaoUpsertQuery.SQL.Text :=
      'insert into endereco_integracao (idendereco, dsuf, nmcidade, nmbairro, nmlogradouro, dscomplemento) ' +
      'values (:idendereco, :dsuf, :nmcidade, :nmbairro, :nmlogradouro, :dscomplemento) ' +
      'on conflict (idendereco) do update set dsuf = excluded.dsuf, nmcidade = excluded.nmcidade, ' +
      'nmbairro = excluded.nmbairro, nmlogradouro = excluded.nmlogradouro, dscomplemento = excluded.dscomplemento';
    LIntegracaoUpsertQuery.ParamByName('idendereco').DataType := ftLargeint;
    LIntegracaoUpsertQuery.ParamByName('dsuf').DataType := ftString;
    LIntegracaoUpsertQuery.ParamByName('nmcidade').DataType := ftString;
    LIntegracaoUpsertQuery.ParamByName('nmbairro').DataType := ftString;
    LIntegracaoUpsertQuery.ParamByName('nmlogradouro').DataType := ftString;
    LIntegracaoUpsertQuery.ParamByName('dscomplemento').DataType := ftString;
    LIntegracaoUpsertQuery.Prepare;

    FConnection.StartTransaction;
    try
      for LPessoa in APessoas do
      begin
        PersistNewPessoaPrepared(LPessoa, LPessoaQuery, LEnderecoQuery,
          LIntegracaoDeleteQuery, LIntegracaoUpsertQuery);
        Inc(Result);
      end;

      FConnection.Commit;
    except
      FConnection.Rollback;
      raise;
    end;
  finally
    LIntegracaoUpsertQuery.Free;
    LIntegracaoDeleteQuery.Free;
    LEnderecoQuery.Free;
    LPessoaQuery.Free;
  end;
end;

function TPessoaRepository.Update(const APessoa: TPessoaCadastroDTO): TPessoaCadastroDTO;
var
  LQuery: TFDQuery;
  LCepAnterior: string;
begin
  LQuery := NewQuery;
  try
    FConnection.StartTransaction;
    try
      LCepAnterior := '';
      if APessoa.Endereco.IdEndereco > 0 then
      begin
        LQuery.SQL.Text := 'select dscep from endereco where idendereco = :idendereco';
        LQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
        LQuery.Open;
        if not LQuery.IsEmpty then
          LCepAnterior := Trim(LQuery.FieldByName('dscep').AsString);
        LQuery.Close;
      end;

      LQuery.SQL.Text :=
        'update pessoa set flnatureza = :flnatureza, dsdocumento = :dsdocumento, nmprimeiro = :nmprimeiro, ' +
        'nmsegundo = :nmsegundo, dtregistro = :dtregistro where idpessoa = :idpessoa';
      LQuery.ParamByName('idpessoa').AsLargeInt := APessoa.IdPessoa;
      LQuery.ParamByName('flnatureza').AsSmallInt := APessoa.FlNatureza;
      LQuery.ParamByName('dsdocumento').AsString := APessoa.DsDocumento;
      LQuery.ParamByName('nmprimeiro').AsString := APessoa.NmPrimeiro;
      LQuery.ParamByName('nmsegundo').AsString := APessoa.NmSegundo;
      LQuery.ParamByName('dtregistro').AsDate := APessoa.DtRegistro;
      LQuery.ExecSQL;

      if APessoa.Endereco.IdEndereco = 0 then
      begin
        LQuery.SQL.Text :=
          'insert into endereco (idpessoa, dscep) values (:idpessoa, :dscep) returning idendereco';
        LQuery.ParamByName('idpessoa').AsLargeInt := APessoa.IdPessoa;
        LQuery.ParamByName('dscep').AsString := APessoa.Endereco.DsCep;
        LQuery.Open;
        APessoa.Endereco.IdEndereco := LQuery.Fields[0].AsLargeInt;
        APessoa.EnderecoIntegracao.IdEndereco := APessoa.Endereco.IdEndereco;
        LQuery.Close;
      end
      else
      begin
        LQuery.SQL.Text := 'update endereco set dscep = :dscep where idendereco = :idendereco';
        LQuery.ParamByName('idendereco').AsLargeInt := APessoa.Endereco.IdEndereco;
        LQuery.ParamByName('dscep').AsString := APessoa.Endereco.DsCep;
        LQuery.ExecSQL;
      end;

      APessoa.Endereco.IdPessoa := APessoa.IdPessoa;
      APessoa.EnderecoIntegracao.IdEndereco := APessoa.Endereco.IdEndereco;

      if not SameText(LCepAnterior, Trim(APessoa.Endereco.DsCep)) then
        ClearIntegracaoData(APessoa);

      SaveIntegracao(APessoa, LQuery);
      FConnection.Commit;
    except
      FConnection.Rollback;
      raise;
    end;

    Result := APessoa.Clone;
  finally
    LQuery.Free;
  end;
end;

function TPessoaRepository.GetById(const AIdPessoa: Int64): TPessoaCadastroDTO;
var
  LQuery: TFDQuery;
begin
  Result := nil;
  LQuery := NewQuery;
  try
    LQuery.SQL.Text := CreateBaseListQuery + ' where p.idpessoa = :idpessoa';
    LQuery.ParamByName('idpessoa').AsLargeInt := AIdPessoa;
    LQuery.Open;
    if not LQuery.IsEmpty then
    begin
      Result := TPessoaCadastroDTO.Create;
      FillPessoaFromQuery(LQuery, Result);
    end;
    LQuery.Close;
  finally
    LQuery.Free;
  end;
end;

function TPessoaRepository.ListAll: TObjectList<TPessoaCadastroDTO>;
begin
  Result := ListByFiltro(nil);
end;

function TPessoaRepository.ListEnderecosPendentesCep: TObjectList<TEnderecoDTO>;
var
  LQuery: TFDQuery;
  LEndereco: TEnderecoDTO;
begin
  Result := TObjectList<TEnderecoDTO>.Create(True);
  LQuery := NewQuery;
  try
    LQuery.SQL.Text :=
      'select e.idendereco, e.idpessoa, e.dscep ' +
      'from endereco e ' +
      'left join endereco_integracao i on i.idendereco = e.idendereco ' +
      'where trim(coalesce(e.dscep, '''')) <> '''' ' +
      'and (trim(coalesce(i.dsuf, '''')) = '''' or trim(coalesce(i.nmcidade, '''')) = '''') ' +
      'order by e.idendereco';
    LQuery.Open;
    while not LQuery.Eof do
    begin
      LEndereco := TEnderecoDTO.Create;
      LEndereco.IdEndereco := LQuery.FieldByName('idendereco').AsLargeInt;
      LEndereco.IdPessoa := LQuery.FieldByName('idpessoa').AsLargeInt;
      LEndereco.DsCep := LQuery.FieldByName('dscep').AsString;
      Result.Add(LEndereco);
      LQuery.Next;
    end;
    LQuery.Close;
  finally
    LQuery.Free;
  end;
end;

function TPessoaRepository.ListByFiltro(const AFiltro: TPessoaFiltroDTO): TObjectList<TPessoaCadastroDTO>;
var
  LQuery: TFDQuery;
  LPessoa: TPessoaCadastroDTO;
begin
  Result := TObjectList<TPessoaCadastroDTO>.Create(True);
  LQuery := NewQuery;
  try
    LQuery.SQL.Text := CreateBaseListQuery + ' where 1=1';

    if (AFiltro <> nil) and (AFiltro.FlNatureza >= 0) then
    begin
      LQuery.SQL.Add('and p.flnatureza = :flnatureza');
      LQuery.ParamByName('flnatureza').AsInteger := AFiltro.FlNatureza;
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.DsDocumento) <> '') then
    begin
      LQuery.SQL.Add('and p.dsdocumento ilike :dsdocumento');
      LQuery.ParamByName('dsdocumento').AsString := '%' + Trim(AFiltro.DsDocumento) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.NmPrimeiro) <> '') then
    begin
      LQuery.SQL.Add('and p.nmprimeiro ilike :nmprimeiro');
      LQuery.ParamByName('nmprimeiro').AsString := '%' + Trim(AFiltro.NmPrimeiro) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.NmSegundo) <> '') then
    begin
      LQuery.SQL.Add('and p.nmsegundo ilike :nmsegundo');
      LQuery.ParamByName('nmsegundo').AsString := '%' + Trim(AFiltro.NmSegundo) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.DsCep) <> '') then
    begin
      LQuery.SQL.Add('and e.dscep ilike :dscep');
      LQuery.ParamByName('dscep').AsString := '%' + Trim(AFiltro.DsCep) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.DsUf) <> '') then
    begin
      LQuery.SQL.Add('and coalesce(i.dsuf, '''') ilike :dsuf');
      LQuery.ParamByName('dsuf').AsString := '%' + Trim(AFiltro.DsUf) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.NmCidade) <> '') then
    begin
      LQuery.SQL.Add('and coalesce(i.nmcidade, '''') ilike :nmcidade');
      LQuery.ParamByName('nmcidade').AsString := '%' + Trim(AFiltro.NmCidade) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.NmBairro) <> '') then
    begin
      LQuery.SQL.Add('and coalesce(i.nmbairro, '''') ilike :nmbairro');
      LQuery.ParamByName('nmbairro').AsString := '%' + Trim(AFiltro.NmBairro) + '%';
    end;

    if (AFiltro <> nil) and (Trim(AFiltro.StatusIntegracao) <> '') and
       (not SameText(Trim(AFiltro.StatusIntegracao), 'Todos')) then
    begin
      if SameText(Trim(AFiltro.StatusIntegracao), 'Integrado') then
        LQuery.SQL.Add('and trim(coalesce(i.nmcidade, '''')) <> ''''')
      else if SameText(Trim(AFiltro.StatusIntegracao), 'Pendente') then
        LQuery.SQL.Add('and trim(coalesce(i.nmcidade, '''')) = ''''');
    end;

    LQuery.SQL.Add('order by p.idpessoa');
    LQuery.Open;
    while not LQuery.Eof do
    begin
      LPessoa := TPessoaCadastroDTO.Create;
      FillPessoaFromQuery(LQuery, LPessoa);
      Result.Add(LPessoa);
      LQuery.Next;
    end;
    LQuery.Close;
  finally
    LQuery.Free;
  end;
end;

function TPessoaRepository.ListIdsPendentesCep: TList<Int64>;
var
  LQuery: TFDQuery;
begin
  Result := TList<Int64>.Create;
  LQuery := NewQuery;
  try
    try
      LQuery.SQL.Text :=
        'select p.idpessoa '+
        'from pessoa p '+
        'inner join endereco e on e.idpessoa = p.idpessoa '+
        'left join endereco_integracao i on i.idendereco = e.idendereco '+
        'where trim(coalesce(e.dscep, '''')) <> '''' ' +
        'and (trim(coalesce(i.dsuf, '''')) = '''' or trim(coalesce(i.nmcidade, '''')) = '''') '+
        'order by p.idpessoa';
      LQuery.Open;
      while not LQuery.Eof do
      begin
        Result.Add(LQuery.FieldByName('idpessoa').AsLargeInt);
        LQuery.Next;
      end;
      LQuery.Close;
    except
      Result.Free;
      raise;
    end;
  finally
    LQuery.Free;
  end;
end;

procedure TPessoaRepository.SaveIntegracaoByEndereco(const AIdEndereco: Int64;
  const AIntegracao: TEnderecoIntegracaoDTO);
var
  LQuery: TFDQuery;
  LHasIntegracao: Boolean;
begin
  LQuery := NewQuery;
  try
    FConnection.StartTransaction;
    try
      LHasIntegracao := (AIntegracao <> nil) and (
        (Trim(AIntegracao.DsUf) <> '') or
        (Trim(AIntegracao.NmCidade) <> '') or
        (Trim(AIntegracao.NmBairro) <> '') or
        (Trim(AIntegracao.NmLogradouro) <> '') or
        (Trim(AIntegracao.DsComplemento) <> ''));

      if not LHasIntegracao then
      begin
        LQuery.SQL.Text := 'delete from endereco_integracao where idendereco = :idendereco';
        LQuery.ParamByName('idendereco').AsLargeInt := AIdEndereco;
        LQuery.ExecSQL;
      end
      else
      begin
        LQuery.SQL.Text :=
          'insert into endereco_integracao (idendereco, dsuf, nmcidade, nmbairro, nmlogradouro, dscomplemento) ' +
          'values (:idendereco, :dsuf, :nmcidade, :nmbairro, :nmlogradouro, :dscomplemento) ' +
          'on conflict (idendereco) do update set dsuf = excluded.dsuf, nmcidade = excluded.nmcidade, ' +
          'nmbairro = excluded.nmbairro, nmlogradouro = excluded.nmlogradouro, dscomplemento = excluded.dscomplemento';
        LQuery.ParamByName('idendereco').AsLargeInt := AIdEndereco;
        LQuery.ParamByName('dsuf').AsString := AIntegracao.DsUf;
        LQuery.ParamByName('nmcidade').AsString := AIntegracao.NmCidade;
        LQuery.ParamByName('nmbairro').AsString := AIntegracao.NmBairro;
        LQuery.ParamByName('nmlogradouro').AsString := AIntegracao.NmLogradouro;
        LQuery.ParamByName('dscomplemento').AsString := AIntegracao.DsComplemento;
        LQuery.ExecSQL;
      end;

      FConnection.Commit;
    except
      FConnection.Rollback;
      raise;
    end;
  finally
    LQuery.Free;
  end;
end;

procedure TPessoaRepository.Delete(const AIdPessoa: Int64);
var
  LQuery: TFDQuery;
begin
  LQuery := NewQuery;
  try
    FConnection.StartTransaction;
    try
      LQuery.SQL.Text := 'delete from pessoa where idpessoa = :idpessoa';
      LQuery.ParamByName('idpessoa').AsLargeInt := AIdPessoa;
      LQuery.ExecSQL;
      FConnection.Commit;
    except
      FConnection.Rollback;
      raise;
    end;
  finally
    LQuery.Free;
  end;
end;

end.

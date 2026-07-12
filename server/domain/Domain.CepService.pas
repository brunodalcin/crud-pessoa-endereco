unit Domain.CepService;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,
  System.Math,
  System.Net.HttpClient,
  EnderecoDTO,
  PessoaCadastroDTO,
  CepAtualizacaoResumoDTO,
  EnderecoIntegracaoDTO,
  Infra.DB,
  Infra.PessoaRepository,
  Infra.AppContext,
  Infra.ViaCepService;

type
  TCepService = class
  private
    FPessoaRepository: TPessoaRepository;
    FViaCepService: TViaCepService;
    class function ConsultarCepComRetry(const AViaCepService: TViaCepService;
      const ACep: string): TEnderecoIntegracaoDTO; static;
    class function NormalizarCep(const ACep: string): string; static;
  public
    constructor Create(const APessoaRepository: TPessoaRepository;
      const AViaCepService: TViaCepService);

    function ConsultarCep(const ACep: string): TEnderecoIntegracaoDTO;
    function AtualizarPessoaPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
    function AtualizarPendentes: TCepAtualizacaoResumoDTO;
  end;

implementation

uses
  System.SysUtils;

constructor TCepService.Create(const APessoaRepository: TPessoaRepository;
  const AViaCepService: TViaCepService);
begin
  inherited Create;
  FPessoaRepository := APessoaRepository;
  FViaCepService := AViaCepService;
end;

class function TCepService.NormalizarCep(const ACep: string): string;
var
  LChar: Char;
begin
  Result := '';
  for LChar in Trim(ACep) do
    if CharInSet(LChar, ['0'..'9']) then
      Result := Result + LChar;
end;

function TCepService.ConsultarCep(const ACep: string): TEnderecoIntegracaoDTO;
begin
  Result := FViaCepService.Consultar(ACep);
end;

class function TCepService.ConsultarCepComRetry(const AViaCepService: TViaCepService;
  const ACep: string): TEnderecoIntegracaoDTO;
const
  RETRY_DELAYS_MS: array[0..2] of Integer = (0, 750, 2000);
var
  I: Integer;
begin
  Result := nil;
  for I := Low(RETRY_DELAYS_MS) to High(RETRY_DELAYS_MS) do
  begin
    if RETRY_DELAYS_MS[I] > 0 then
      Sleep(RETRY_DELAYS_MS[I]);

    try
      Exit(AViaCepService.Consultar(ACep));
    except
      on E: Exception do
      begin
        if I = High(RETRY_DELAYS_MS) then
          raise;

        if (Pos('429', E.Message) = 0) and
           (Pos('bloque', LowerCase(E.Message)) = 0) and
           (Pos('consultar', LowerCase(E.Message)) = 0) then
          raise;
      end;
    end;
  end;
end;

function TCepService.AtualizarPessoaPorId(const AIdPessoa: Int64): TPessoaCadastroDTO;
var
  LPessoa: TPessoaCadastroDTO;
  LIntegracao: TEnderecoIntegracaoDTO;
begin
  LPessoa := FPessoaRepository.GetById(AIdPessoa);
  if LPessoa = nil then
    raise Exception.Create('Pessoa nao encontrada.');

  try
    LIntegracao := FViaCepService.Consultar(LPessoa.Endereco.DsCep);
    try
      LPessoa.EnderecoIntegracao.Assign(LIntegracao);
      LPessoa.EnderecoIntegracao.IdEndereco := LPessoa.Endereco.IdEndereco;
      Result := FPessoaRepository.Update(LPessoa);
    finally
      LIntegracao.Free;
    end;
  finally
    LPessoa.Free;
  end;
end;

function TCepService.AtualizarPendentes: TCepAtualizacaoResumoDTO;
var
  LPendencias: TObjectList<TEnderecoDTO>;
  LIndice: Integer;
  LLock: TObject;
  LThreads: TObjectList<TThread>;
  LWorkerThread: TThread;
  LWorkerCount: Integer;
  I: Integer;
  LProcessados: Integer;
  LAtualizados: Integer;
  LFalhas: Integer;
  LPrimeiraFalha: string;
  LCache: TObjectDictionary<string, TEnderecoIntegracaoDTO>;
begin
  Result := TCepAtualizacaoResumoDTO.Create;
  LPendencias := FPessoaRepository.ListEnderecosPendentesCep;
  LThreads := TObjectList<TThread>.Create(True);
  LCache := TObjectDictionary<string, TEnderecoIntegracaoDTO>.Create([doOwnsValues]);
  LLock := TObject.Create;
  try
    Result.Total := LPendencias.Count;
    if LPendencias.Count = 0 then
      Exit;

    LIndice := 0;
    LProcessados := 0;
    LAtualizados := 0;
    LFalhas := 0;
    LPrimeiraFalha := '';
    LWorkerCount := Min(2, LPendencias.Count);

    for I := 1 to LWorkerCount do
    begin
      LWorkerThread := (TThread.CreateAnonymousThread(
        procedure
        var
          LEndereco: TEnderecoDTO;
          LDB: TInfraDB;
          LRepo: TPessoaRepository;
//          LHttp: THTTPClient;
          LViaCep: TViaCepService;
          LIntegracao: TEnderecoIntegracaoDTO;
          LIntegracaoCache: TEnderecoIntegracaoDTO;
          LCepNormalizado: string;
        begin
          LDB := TInfraDB.Create(TAppContext.Config);
//          LHttp := THTTPClient.Create;
          try
//            LHttp.ConnectionTimeout := 15000;
//            LHttp.ResponseTimeout := 45000;
            LDB.Open;
            LRepo := TPessoaRepository.Create(LDB.Connection);
            try
//              LViaCep := TViaCepService.Create(LHttp);
              LViaCep := TViaCepService.Create;
              try
                while True do
                begin
                  TMonitor.Enter(LLock);
                  try
                    if LIndice >= LPendencias.Count then
                      Break;
                    LEndereco := LPendencias[LIndice].Clone;
                    Inc(LIndice);
                  finally
                    TMonitor.Exit(LLock);
                  end;

                  try
                    LCepNormalizado := NormalizarCep(LEndereco.DsCep);

                    LIntegracaoCache := nil;
                    TMonitor.Enter(LLock);
                    try
                      if LCache.TryGetValue(LCepNormalizado, LIntegracaoCache) then
                        LIntegracao := LIntegracaoCache.Clone
                      else
                        LIntegracao := nil;
                    finally
                      TMonitor.Exit(LLock);
                    end;

                    if LIntegracao = nil then
                    begin
                      LIntegracao := ConsultarCepComRetry(LViaCep, LCepNormalizado);
                      TMonitor.Enter(LLock);
                      try
                        if not LCache.ContainsKey(LCepNormalizado) then
                          LCache.Add(LCepNormalizado, LIntegracao.Clone);
                      finally
                        TMonitor.Exit(LLock);
                      end;
                    end;

                    try
                      LIntegracao.IdEndereco := LEndereco.IdEndereco;
                      LRepo.SaveIntegracaoByEndereco(LEndereco.IdEndereco, LIntegracao);
                      TInterlocked.Increment(LAtualizados);
                    finally
                      LIntegracao.Free;
                    end;
                  except
                    on E: Exception do
                    begin
                      TMonitor.Enter(LLock);
                      try
                        if LPrimeiraFalha = '' then
                          LPrimeiraFalha := E.Message;
                      finally
                        TMonitor.Exit(LLock);
                      end;
                      TInterlocked.Increment(LFalhas);
                    end;
                  end;

                  LEndereco.Free;
                  TInterlocked.Increment(LProcessados);
                end;
              finally
                LViaCep.Free;
              end;
            finally
              LRepo.Free;
            end;
          finally
//            LHttp.Free;
            LDB.Free;
          end;
        end));
    end;
    //preciso esperar todas as threads finalizarem, não posso permitir que se autodestruam
    //pois iria perder a referencia da soma de resultados e dar o free com segurança
    LWorkerThread.FreeOnTerminate := False;
    LThreads.Add(LWorkerThread);

    for I := 0 to LThreads.Count - 1 do
      LThreads[I].Start;

    for I := 0 to LThreads.Count - 1 do
      LThreads[I].WaitFor;

    Result.Processados := LProcessados;
    Result.Atualizados := LAtualizados;
    Result.Falhas := LFalhas;
  finally
    LLock.Free;
    LCache.Free;
    LThreads.Free;
    LPendencias.Free;
  end;
end;

end.

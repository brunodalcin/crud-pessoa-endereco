# Cadastro Local

[English version](README.en.md)

Aplicativo de desktop para cadastrar pessoas e endereços. Funciona inteiramente no seu computador, sem servidor, sem conta e sem Docker. A internet só é usada para consultar CEPs.

A interface é feita em **Electron, React e TypeScript**. As regras, o banco e as tarefas em segundo plano ficam em um motor escrito em **Go**, com **SQLite**.

![Importação de 50 mil pessoas, consulta dos CEPs e busca](docs/images/demo.gif)

## O que ele faz

- **Cadastro** com validação de CPF e CNPJ, inclusive o CNPJ alfanumérico, e endereço preenchido pelo CEP.
- **Importação de CSV em segundo plano**, com progresso em tempo real e cancelamento. As linhas válidas entram, e as inválidas vão para um relatório com o número da linha e o motivo.
- **Consulta de CEPs em lote** no ViaCEP. Cada CEP é consultado uma única vez: as 50 mil pessoas do exemplo custam 11 requisições.
- **Busca** por nome ou documento, sem depender de acentos, com filtros, ordenação e paginação.
- **Backup e restauração** do banco, com volta automática se o arquivo escolhido não servir.

| Painel | Relatório de erros |
| --- | --- |
| ![Painel](docs/images/dashboard.png) | ![Relatório](docs/images/report.png) |
| **Cadastro** | **Tema escuro** |
| ![Cadastro](docs/images/form.png) | ![Tema escuro](docs/images/dashboard-dark.png) |
| **Importação em andamento** | **Busca entre 50 mil pessoas** |
| ![Importação em andamento](docs/images/importing.png) | ![Busca](docs/images/search.png) |

## Como experimentar

Baixe o instalador para Windows na página de [Releases](https://github.com/brunodalcin/crud-pessoa-endereco/releases). Ao abrir, escolha **Dados de exemplo** para carregar 50 mil pessoas fictícias.

O instalador não tem assinatura digital paga, então o Windows pode exibir o aviso "O Windows protegeu o computador". Para continuar, clique em **Mais informações** e depois em **Executar assim mesmo**. Se preferir, compile a partir do código.

### A partir do código

Você precisa do [Go](https://go.dev/dl/) (versão indicada em `engine/go.mod`) e do [Node.js](https://nodejs.org/) 22.12 ou mais recente.

```bash
cd desktop
npm ci
npm run dev
```

Para gerar o instalador no Windows, use `npm run package`. O resultado fica em `desktop/release`.

## Como funciona

```mermaid
flowchart LR
  UI["Interface<br/>React"] -->|"app://cadastro/api"| Main["Processo principal<br/>Electron"]
  Main -->|"HTTP em 127.0.0.1<br/>com chave da sessão"| Engine["Motor<br/>Go"]
  Engine --> DB[("SQLite")]
  Engine -->|"CEPs novos"| ViaCEP["ViaCEP"]
```

O Electron inicia o motor com uma chave aleatória, criada a cada abertura. O motor escolhe uma porta livre e recusa qualquer requisição sem a chave. A interface fala apenas com o processo principal, que repassa as chamadas: ela nunca conhece a porta nem a chave. Se o Electron fechar ou travar, o motor percebe e se encerra.

```text
engine/              Motor em Go
  api/               Contrato da API (OpenAPI)
  cmd/engine/        Executável
  internal/person/   Regras e persistência de pessoas
  internal/importer/ Importação de CSV
  internal/cep/      Consulta de CEPs e cache
  internal/job/      Tarefas em segundo plano
desktop/             Aplicativo Electron
  src/main/          Janela, motor, backup e protocolo app://
  src/renderer/      Interface React
  e2e/               Testes que abrem o aplicativo de verdade
docs/adr/            Decisões de arquitetura
```

As principais decisões, com as alternativas descartadas, estão registradas em [docs/adr](docs/adr).

## Testes

```bash
cd engine
go test ./...
```

```bash
cd desktop
npm test
```

```bash
cd desktop
npm run test:e2e
```

Há também uma rotina de homologação, que abre o aplicativo real, percorre as telas, tenta cadastros diferentes e faz um pequeno teste de stress:

```bash
cd desktop
npm run test:qa
```

O relatório, com prints e medições, fica em `desktop/qa-report/index.html`. Cada teste usa um banco temporário, então os seus dados não são tocados. O ViaCEP é simulado; para incluir uma consulta ao serviço real, defina `QA_VIACEP_REAL=1`.

Os testes do motor passam pela API HTTP e por um SQLite reais. Os de ponta a ponta abrem o Electron e percorrem cadastro, importação, consulta de CEPs, backup e restauração. O ViaCEP é simulado, para que não dependam da internet. A cada push, o GitHub Actions roda tudo, gera o instalador, instala o aplicativo no Windows, repete os testes nele e consulta um CEP no ViaCEP real.

## Desempenho

Tempo entre enviar o arquivo e o fim da importação, com todas as linhas válidas. É a mediana de três rodadas:

| Linhas do CSV | Tempo |
| --- | --- |
| 1.000 | 0,1 s |
| 10.000 | 0,3 s |
| 50.000 | 1,5 s |
| 100.000 | 3,0 s |

Com 161 mil pessoas no banco, a busca por CPF respondeu em 63 ms (mediana).

No teste de stress, 2.000 cadastros enviados com 32 requisições simultâneas foram todos gravados. De 100 tentativas simultâneas de cadastrar o mesmo CPF, só uma foi aceita. Derrubar o aplicativo durante uma importação não corrompeu o banco.

As medições são de uma máquina Linux na nuvem com 4 núcleos, então os tempos no seu computador serão outros. Para medir nele, rode `npm run test:qa`.

## Formato do CSV

```text
tipo;documento;primeiro_nome;segundo_nome;cep
0;529.982.247-25;João;Silva;01001-000
1;12.ABC.345/01DE-35;Padaria;Central;20040-002
```

O tipo é `0` para pessoa física e `1` para jurídica. O cabeçalho é opcional, e o arquivo pode estar em UTF-8 ou no formato que o Excel salva (Windows-1252).

## Fora do escopo

- **Login e permissões.** Os dados pertencem a quem usa o computador, e a proteção é a da conta do sistema operacional. O banco não é criptografado.
- **Mais de um endereço por pessoa.**
- **Sincronização entre computadores.** O backup é um arquivo único, que pode ser levado para outro.

## De onde veio

A primeira versão era um cliente Delphi/VCL com uma API REST e PostgreSQL. A reescrita manteve o domínio e corrigiu problemas daquela versão, como importações gravadas pela metade sem aviso, listagens sem paginação e CEPs inexistentes consultados para sempre. O [código original](https://github.com/brunodalcin/crud-pessoa-endereco/tree/681155c6404a98ad10bd471acd7d09d758208f27) continua no histórico.

## Licença

[MIT](LICENSE)

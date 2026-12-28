# Cadastro Local

[Versão em português](README.md)

A desktop application to register people and their addresses. It runs entirely on your computer, with no server, no account and no Docker. The internet is only used to look up Brazilian postal codes (CEP).

The interface is built with **Electron, React and TypeScript**. The rules, the database and the background tasks live in an engine written in **Go**, on top of **SQLite**. The interface is in Portuguese; code and commits are in English.

![Importing 50,000 people, resolving their postal codes and searching](docs/images/demo.gif)

## What it does

- **Registration** with CPF and CNPJ validation, including the alphanumeric CNPJ, and an address filled in from the postal code.
- **Background CSV import** with live progress and cancellation. Valid lines are saved; the others go to a report with their line number and reason.
- **Bulk postal code lookup** through ViaCEP. Each code is requested once: the 50,000 people in the sample cost 11 requests.
- **Search** by name or document, ignoring accents, with filters, sorting and pagination.
- **Backup and restore**, rolling back by itself when the chosen file is not usable.

## Try it

Download the Windows installer from [Releases](https://github.com/brunodalcin/crud-pessoa-endereco/releases), open the application and choose **Dados de exemplo** to load 50,000 fictional people. The installer has no paid signature, so Windows may warn about it: choose **More info**, then **Run anyway**.

To run it from source you need [Go](https://go.dev/dl/) (the version in `engine/go.mod`) and [Node.js](https://nodejs.org/) 22.12 or later:

```bash
cd desktop
npm ci
npm run dev
```

## How it works

```mermaid
flowchart LR
  UI["Interface<br/>React"] -->|"app://cadastro/api"| Main["Main process<br/>Electron"]
  Main -->|"HTTP on 127.0.0.1<br/>with a session token"| Engine["Engine<br/>Go"]
  Engine --> DB[("SQLite")]
  Engine -->|"new postal codes"| ViaCEP["ViaCEP"]
```

Electron starts the engine with a random token, created on every launch. The engine picks a free port and refuses any request without the token. The interface only talks to the main process, which forwards its calls, so it never learns the port or the token. If Electron closes or crashes, the engine notices and exits.

The main decisions, and the alternatives they ruled out, are in [docs/adr](docs/adr). The API contract is in [engine/api/openapi.yaml](engine/api/openapi.yaml).

## Tests

- `go test ./...` in `engine`: rules, plus the whole API over real HTTP and a real SQLite file.
- `npm test` in `desktop`: React pages and the restore procedure.
- `npm run test:e2e` in `desktop`: opens the real application and goes through registration, import, postal code lookup, backup and restore.
- `npm run test:qa` in `desktop`: acceptance and small stress run with screenshots. The report goes to `desktop/qa-report/index.html`.

ViaCEP is simulated in all of them. On each push, GitHub Actions runs everything, builds the installer, installs the application on Windows, repeats the tests on it and looks one postal code up in the real ViaCEP.

## Performance

From sending the file to the end of the import, with every line valid. Median of three runs:

| CSV lines | Time |
| --- | --- |
| 1,000 | 0.1 s |
| 10,000 | 0.3 s |
| 50,000 | 1.5 s |
| 100,000 | 3.0 s |

With 161,000 people in the database, searching by CPF took 63 ms (median). Measured on a 4-core Linux cloud machine; run `npm run test:qa` to measure on yours.

![An import in progress](docs/images/importing.png)

## Out of scope

Login, more than one address per person, and synchronization between computers. The data belongs to whoever uses the computer, and the database is not encrypted.

## Background

The first version was a Delphi/VCL client with a REST API and PostgreSQL. The rewrite kept the domain and fixed problems of that version, such as imports silently saved halfway, unpaginated listings and nonexistent postal codes looked up forever. The [original code](https://github.com/brunodalcin/crud-pessoa-endereco/tree/681155c6404a98ad10bd471acd7d09d758208f27) is still in the history.

## License

[MIT](LICENSE)

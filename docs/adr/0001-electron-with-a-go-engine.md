# 1. Electron with a Go engine

## Context

The original system was a Delphi client talking to a Delphi REST API and a PostgreSQL server. The new version has to be a single installable application that anyone can try in a minute.

## Decision

The interface runs on Electron. Everything else (rules, database, import, postal codes) runs in a separate Go process that Electron starts and stops.

## Alternatives

- **Electron only.** One language and one process less. The import would then compete with the window for the main process, or need worker threads, and the domain would be tied to Electron.
- **Rust with Tauri.** Much smaller installer, because it uses the browser of the system. It was the strongest alternative; Go won for its simple concurrency and because the engine can be tested and reused without any desktop toolkit.

## Consequences

- The installer carries Chromium, so it is large.
- There is a process to supervise. The engine exits when its standard input closes, which happens even if Electron crashes, so it is never left behind.

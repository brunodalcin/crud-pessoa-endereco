# 3. A local HTTP API behind a token and app://

## Context

The interface and the engine are different processes. A port open on 127.0.0.1 can be reached by any program on the computer, and by any web page that guesses its number.

## Decision

- The engine listens on a random port and requires a token that Electron creates on every launch and passes in an environment variable, because command lines are visible to other processes.
- The page is served from `app://cadastro`. The main process answers that scheme, forwarding `/api` to the engine and adding the token.

## Alternatives

- **Giving the token to the page** and calling the engine directly. It needs CORS, and any script injected into the page could read the token.
- **IPC for everything.** No port at all, but it needs a second contract for streaming, uploads and errors that HTTP already defines, and the engine could no longer be tested on its own.

## Consequences

- The page has a single origin and a strict content security policy.
- The backup route can write to any path, so the main process does not forward it. The page can only ask for a backup, and the user chooses where in a native dialog.
- A program running as the same user can still read the database file. That is outside what this application protects against.

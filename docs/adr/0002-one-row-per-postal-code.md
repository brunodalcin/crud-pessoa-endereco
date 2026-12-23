# 2. SQLite, with one row per postal code

## Context

The old schema stored the result of a postal code lookup per address. 50,000 imported people sharing ten postal codes meant 50,000 pending rows, and a code that does not exist stayed pending forever.

## Decision

- SQLite replaces PostgreSQL: one file, no installation. The driver is written in Go, so no C compiler is needed.
- `postal_codes` has one row per distinct code, with an explicit status: `pending`, `resolved`, `not_found` or `failed`. Only `pending` and `failed` are looked up again.
- An address points to its postal code. The street and district typed by the user are kept apart and shown only when the code has none, as in towns with a single postal code.

## Consequences

- Resolving a code updates everyone who uses it, with one request and one write.
- SQLite accepts one writer at a time. Writes go through a pool with a single connection, while WAL mode keeps reads available during an import.
- A resolved code is never refreshed, so later changes by the post office are not noticed.

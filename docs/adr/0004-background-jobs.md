# 4. Imports and lookups are background jobs

## Context

The old API imported a file inside one request. It saved blocks of 1,000 people and, at the first bad line, returned an error without saying what had already been saved.

## Decision

Imports and bulk lookups are jobs. Starting one answers immediately; progress is broadcast through Server-Sent Events. Each batch saves its people, its errors and the job counters in the same transaction.

## Consequences

- The counters always match the data, even if the computer loses power midway. Such a job is marked as interrupted on the next start.
- A bad line is reported and does not stop the others.
- Documents are unique, so importing the same file again is safe: whoever is already there is reported as a duplicate.
- An import is not all-or-nothing. Cancelling keeps what was already saved, and the interface says so.

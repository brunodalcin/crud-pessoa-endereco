-- One row per distinct CEP. The lookup result belongs to the CEP, not to the
-- person: 50,000 people sharing ten CEPs cost ten requests, not 50,000.
CREATE TABLE postal_codes (
    code       TEXT PRIMARY KEY CHECK (length(code) = 8),
    status     TEXT NOT NULL DEFAULT 'pending'
               CHECK (status IN ('pending', 'resolved', 'not_found', 'failed')),
    state      TEXT NOT NULL DEFAULT '',
    city       TEXT NOT NULL DEFAULT '',
    district   TEXT NOT NULL DEFAULT '',
    street     TEXT NOT NULL DEFAULT '',
    checked_at TEXT
) STRICT, WITHOUT ROWID;

CREATE INDEX postal_codes_status ON postal_codes (status);

CREATE TABLE persons (
    id            INTEGER PRIMARY KEY,
    type          TEXT NOT NULL CHECK (type IN ('individual', 'company')),
    document      TEXT NOT NULL UNIQUE,
    first_name    TEXT NOT NULL,
    last_name     TEXT NOT NULL,
    registered_on TEXT NOT NULL,
    -- Lower-case, accent-free name, so "joao" finds "João".
    search_name   TEXT NOT NULL
) STRICT;

CREATE INDEX persons_search_name ON persons (search_name, id);
CREATE INDEX persons_registered_on ON persons (registered_on, id);

-- person_id as the primary key is what enforces one address per person.
CREATE TABLE addresses (
    person_id   INTEGER PRIMARY KEY REFERENCES persons (id) ON DELETE CASCADE,
    postal_code TEXT NOT NULL REFERENCES postal_codes (code),
    number      TEXT NOT NULL DEFAULT '',
    complement  TEXT NOT NULL DEFAULT '',
    -- Typed by the user, and shown only where the CEP has no such detail
    -- (small towns have a single CEP, without street or district).
    street      TEXT NOT NULL DEFAULT '',
    district    TEXT NOT NULL DEFAULT ''
) STRICT;

CREATE INDEX addresses_postal_code ON addresses (postal_code);

CREATE TABLE jobs (
    id          INTEGER PRIMARY KEY,
    kind        TEXT NOT NULL CHECK (kind IN ('import', 'postal_codes')),
    label       TEXT NOT NULL,
    status      TEXT NOT NULL
                CHECK (status IN ('running', 'completed', 'cancelled', 'interrupted', 'failed')),
    total       INTEGER NOT NULL DEFAULT 0,
    processed   INTEGER NOT NULL DEFAULT 0,
    succeeded   INTEGER NOT NULL DEFAULT 0,
    rejected    INTEGER NOT NULL DEFAULT 0,
    message     TEXT NOT NULL DEFAULT '',
    started_at  TEXT NOT NULL,
    finished_at TEXT
) STRICT;

CREATE TABLE job_errors (
    id      INTEGER PRIMARY KEY,
    job_id  INTEGER NOT NULL REFERENCES jobs (id) ON DELETE CASCADE,
    line    INTEGER,
    value   TEXT NOT NULL,
    reason  TEXT NOT NULL
) STRICT;

CREATE INDEX job_errors_job_id ON job_errors (job_id, id);

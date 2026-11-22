-- Snippet library schema. Postgres 16+ with pgvector >= 0.5 (HNSW).
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- One row per library entry (a file in library/), carrying its metadata.
CREATE TABLE IF NOT EXISTS entries (
    id           text PRIMARY KEY,                 -- stable slug, e.g. rust-axum-handler-apperror
    kind         text NOT NULL CHECK (kind IN ('template','snippet','test_pattern','convention')),
    lang         text NOT NULL CHECK (lang IN ('rust','ts')),
    framework    text[] NOT NULL DEFAULT '{}',      -- {axum,sqlx} / {react,shadcn}
    title        text NOT NULL,
    when_to_use  text NOT NULL,
    deps         jsonb NOT NULL DEFAULT '{}',       -- {"axum":"0.8"} as verified against
    source       text,                              -- repo + path + commit, or library path
    verified_at  date,                              -- NULL until its own tests pass
    content_hash text NOT NULL,                     -- skip re-embedding unchanged files
    updated_at   timestamptz NOT NULL DEFAULT now()
);

-- One row per tree-sitter chunk of an entry. Small entries are a single chunk.
CREATE TABLE IF NOT EXISTS chunks (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    entry_id    text NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
    ordinal     int  NOT NULL,
    symbol      text,                               -- fn / struct / component name, if any
    code        text NOT NULL,
    token_est   int  NOT NULL,                      -- rough size, for the MCP token budget
    embedding   vector(768),                        -- nomic-embed-text dimension
    search_text tsvector,
    UNIQUE (entry_id, ordinal)
);

-- 'simple' config: no English stemming, so identifiers like useForm or query_as stay intact.
CREATE OR REPLACE FUNCTION chunks_search_text() RETURNS trigger AS $$
DECLARE e entries%ROWTYPE;
BEGIN
    SELECT * INTO e FROM entries WHERE id = NEW.entry_id;
    NEW.search_text :=
        setweight(to_tsvector('simple', coalesce(e.title,'')), 'A') ||
        setweight(to_tsvector('simple', coalesce(e.when_to_use,'')), 'A') ||
        setweight(to_tsvector('simple', array_to_string(e.framework,' ')), 'B') ||
        setweight(to_tsvector('simple', coalesce(NEW.symbol,'')), 'B') ||
        setweight(to_tsvector('simple', regexp_replace(NEW.code, '[^A-Za-z0-9_]+', ' ', 'g')), 'C');
    RETURN NEW;
END $$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS chunks_search_text_trg ON chunks;
CREATE TRIGGER chunks_search_text_trg BEFORE INSERT OR UPDATE ON chunks
    FOR EACH ROW EXECUTE FUNCTION chunks_search_text();

CREATE INDEX IF NOT EXISTS chunks_embedding_hnsw ON chunks USING hnsw (embedding vector_cosine_ops);
CREATE INDEX IF NOT EXISTS chunks_search_gin    ON chunks USING gin (search_text);
CREATE INDEX IF NOT EXISTS entries_lang_kind    ON entries (lang, kind);

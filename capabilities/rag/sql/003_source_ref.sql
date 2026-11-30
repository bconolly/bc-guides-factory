-- Optional provenance for an entry: `source_ref` is "<path>@<sha>" (sha may be HEAD) and
-- `source_quote` is one line that should still appear in that file (see rag/stale.py).
-- Backwards compatible and idempotent. Docker runs it after 002 on first start; `rag.ingest`
-- applies it to an existing database. The table is altered only when a column is missing, so a
-- normal ingest takes no table lock.
DO $$
BEGIN
    IF (SELECT count(*) FROM information_schema.columns
         WHERE table_schema = current_schema() AND table_name = 'entries'
           AND column_name IN ('source_ref', 'source_quote')) < 2 THEN
        ALTER TABLE entries ADD COLUMN IF NOT EXISTS source_ref text;
        ALTER TABLE entries ADD COLUMN IF NOT EXISTS source_quote text;
    END IF;
END $$;

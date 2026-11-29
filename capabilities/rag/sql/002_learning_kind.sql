-- Adds the `learning` kind (prose, owner-approved) and the `text` lang. Backwards compatible:
-- existing rows and values stay valid. Idempotent. Docker runs it after 001 on first start;
-- `rag.ingest --learnings` applies it to an existing database before writing.
ALTER TABLE entries DROP CONSTRAINT IF EXISTS entries_kind_check;
ALTER TABLE entries ADD CONSTRAINT entries_kind_check
    CHECK (kind IN ('template','snippet','test_pattern','convention','learning'));
ALTER TABLE entries DROP CONSTRAINT IF EXISTS entries_lang_check;
ALTER TABLE entries ADD CONSTRAINT entries_lang_check CHECK (lang IN ('rust','ts','text'));

-- Document Template Management and the "Printing" request status.

-- New status between Processing and Ready for Pickup. Existing codes stay;
-- the app shows 'submitted' as "Pending" and 'claimed' as "Completed".
ALTER TABLE document_requests DROP CONSTRAINT document_requests_status_check;
ALTER TABLE document_requests ADD CONSTRAINT document_requests_status_check
  CHECK (status IN ('submitted','under_review','processing','printing',
                    'ready_for_pickup','claimed','rejected','cancelled'));

-- One template per document type: the editable page (HTML made from the
-- uploaded .docx, or from the built-in format) and the original file.
-- Kept apart from document_types so the large file is only read when needed.
-- No row means the type uses its built-in format.
CREATE TABLE document_templates (
  document_type_id BIGINT PRIMARY KEY REFERENCES document_types(id) ON DELETE CASCADE,
  html             TEXT NOT NULL,
  source_file      BYTEA,           -- the uploaded .docx, if any
  source_name      TEXT,
  source_size      INT,
  updated_by       BIGINT REFERENCES users(id),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Prepared documents are now edited as formatted pages (HTML). Older rows
-- that only have the field form (content) are regenerated from the template.
ALTER TABLE document_request_documents ADD COLUMN html TEXT;
ALTER TABLE document_request_documents ALTER COLUMN content DROP NOT NULL;

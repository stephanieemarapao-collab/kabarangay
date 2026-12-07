-- Document preparation: payment indicator per document type, and the
-- admin-edited copy of each requested document (one per request).

-- Informational only: payment is made in person at the barangay office.
ALTER TABLE document_types ADD COLUMN requires_payment BOOLEAN NOT NULL DEFAULT FALSE;
UPDATE document_types SET requires_payment = TRUE
 WHERE name IN ('Barangay Clearance', 'Certificate of Residency', 'Barangay ID');

-- The document an official prepared for one request. No row means the
-- request still uses its type's default template. Edits here never touch
-- other requests or the template itself.
CREATE TABLE document_request_documents (
  document_request_id BIGINT PRIMARY KEY REFERENCES document_requests(id) ON DELETE CASCADE,
  template_key        TEXT NOT NULL,
  content             JSONB NOT NULL,
  updated_by          BIGINT REFERENCES users(id),
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- The fee for a document, shown to residents as a note only: it is paid in
-- person at the barangay office (no online payment). NULL = not set.
ALTER TABLE document_types ADD COLUMN fee_amount NUMERIC(10, 2)
  CHECK (fee_amount IS NULL OR (fee_amount > 0 AND fee_amount <= 100000));

-- The demo fee notes repeat what the fee line now says; clear them unless
-- the barangay has changed them.
UPDATE document_types SET fee_note = NULL
 WHERE fee_note IN ('Fee, if any, is paid at the barangay hall upon pickup.',
                    'Usually free; confirm at the barangay hall.');

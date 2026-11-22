-- Admin-assisted password recovery: a temporary password must be changed at next sign-in.
ALTER TABLE users ADD COLUMN must_change_password BOOLEAN NOT NULL DEFAULT FALSE;

-- DEMONSTRATION DATA: document types to be confirmed with Barangay San Andres
-- officials. Edit or deactivate them from the admin dashboard.
INSERT INTO document_types (name, description, requirements, fee_note) VALUES
  ('Barangay Clearance', 'Certifies that the resident has no derogatory record in the barangay.',
   'Bring a valid ID upon pickup.', 'Fee, if any, is paid at the barangay hall upon pickup.'),
  ('Certificate of Residency', 'Certifies that the resident lives in Barangay San Andres.',
   'Bring a valid ID upon pickup.', 'Fee, if any, is paid at the barangay hall upon pickup.'),
  ('Certificate of Indigency', 'Certifies the resident''s low-income status for assistance applications.',
   'Bring a valid ID upon pickup.', 'Usually free; confirm at the barangay hall.'),
  ('Barangay ID', 'Identification card issued by the barangay.',
   'Bring a 1x1 photo and a valid ID upon pickup.', 'Fee, if any, is paid at the barangay hall upon pickup.');

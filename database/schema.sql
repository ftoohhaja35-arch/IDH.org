-- HOPE Caravan System (HCS) V1.2
-- Database schema for Supabase / PostgreSQL
-- Owner: Eng. Fath Al-Rahman Gamareldin — HOPE Medical Caravan / IDH
-- Sites: Tawila, El Fasher, El Geneina, Zalingei, Nyala
--
-- The same columns are created in SQLite by database/schema_sqlite.sql.
-- Differences on purpose:
--   * quantity_available is GENERATED here. SQLite on older Android builds
--     cannot rely on generated columns, so the device stores it as a normal
--     integer maintained by the app and by a trigger.
--   * Booleans are real BOOLEAN here and 0/1 integers in SQLite.
-- Sync from the device must omit quantity_available (Postgres rejects inserts
-- into a generated column) and send JSON booleans for the flag columns.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Patients
-- ---------------------------------------------------------------------------
CREATE TABLE patients (
  id TEXT PRIMARY KEY,
  qr_code TEXT UNIQUE,
  full_name TEXT NOT NULL,
  full_name_en TEXT,
  age INTEGER CHECK (age IS NULL OR (age >= 0 AND age <= 120)),
  age_months INTEGER CHECK (age_months IS NULL OR (age_months >= 0 AND age_months <= 228)),
  gender TEXT CHECK (gender IN ('Male', 'Female')),
  phone TEXT,
  location TEXT, -- Tawila, El Fasher, El Geneina, Zalingei, Nyala
  camp_name TEXT,
  photo_url TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_by TEXT,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 2. Visits (registration + triage + consultation)
-- ---------------------------------------------------------------------------
CREATE TABLE visits (
  id TEXT PRIMARY KEY,
  patient_id TEXT NOT NULL REFERENCES patients(id),
  site TEXT NOT NULL,
  visit_date DATE NOT NULL,
  temperature REAL,
  blood_pressure TEXT,
  weight REAL,
  height REAL,
  muac REAL,
  symptoms TEXT,          -- JSON array of symptom ids
  danger_signs TEXT,      -- JSON array of danger-sign ids
  triage_score INTEGER,
  triage_color TEXT CHECK (triage_color IS NULL OR triage_color IN ('green', 'yellow', 'red')),
  diagnosis TEXT,
  icd10_code TEXT,
  treatment TEXT,
  prescription TEXT,      -- JSON array of {drug_id, drug_name, quantity, dose, dispensed}
  lab_requests TEXT,      -- JSON array of {test_type, status}
  doctor_id TEXT,
  notes TEXT,
  status TEXT NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting', 'consulted', 'done')),
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 3. Laboratory
-- ---------------------------------------------------------------------------
CREATE TABLE lab_results (
  id TEXT PRIMARY KEY,
  visit_id TEXT NOT NULL REFERENCES visits(id),
  test_type TEXT, -- Malaria, Hemoglobin, Blood Sugar, Urine
  result TEXT,
  unit TEXT,
  lab_tech TEXT,
  notified BOOLEAN NOT NULL DEFAULT FALSE,
  acknowledged BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 4. Pharmacy stock
-- quantity_available is always quantity_in - quantity_out.
-- ---------------------------------------------------------------------------
CREATE TABLE pharmacy_stock (
  id TEXT PRIMARY KEY,
  drug_name TEXT NOT NULL,
  quantity_in INTEGER NOT NULL DEFAULT 0 CHECK (quantity_in >= 0),
  quantity_out INTEGER NOT NULL DEFAULT 0 CHECK (quantity_out >= 0),
  quantity_available INTEGER GENERATED ALWAYS AS (quantity_in - quantity_out) STORED,
  expiry_date DATE,
  site TEXT,
  unit TEXT,
  min_level INTEGER NOT NULL DEFAULT 20 CHECK (min_level >= 0),
  batch_number TEXT,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT stock_not_overdrawn CHECK (quantity_in >= quantity_out)
);

-- ---------------------------------------------------------------------------
-- 5. Dispensing (written when the pharmacist confirms a dispense)
-- ---------------------------------------------------------------------------
CREATE TABLE pharmacy_dispensing (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  drug_id TEXT REFERENCES pharmacy_stock(id),
  quantity INTEGER CHECK (quantity IS NULL OR quantity > 0),
  dose TEXT,
  dispensed_by TEXT,
  dispensed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 6. Nutrition
-- ---------------------------------------------------------------------------
CREATE TABLE nutrition (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  muac REAL,
  weight_kg REAL,
  height_cm REAL,
  oedema BOOLEAN NOT NULL DEFAULT FALSE,
  whz REAL,
  bmiz REAL,
  bmi REAL,
  nutrition_status TEXT, -- Normal, MAM, SAM, Unknown
  referred_to_otp BOOLEAN NOT NULL DEFAULT FALSE,
  referred_to_sfp BOOLEAN NOT NULL DEFAULT FALSE,
  needs_inpatient BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 7. Referrals
-- ---------------------------------------------------------------------------
CREATE TABLE referrals (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  hospital_name TEXT,
  reason TEXT,
  status TEXT CHECK (status IN ('Pending', 'Arrived', 'Completed', 'Escalated')),
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 8. Users
-- role 'Lab' is shown in the app as "Lab Tech / فني مختبر".
-- role 'MedicalDirector' is the General Medical Director / المدير الطبي العام.
-- password_hash = hex sha256(password_salt || '|' || password)
-- ---------------------------------------------------------------------------
CREATE TABLE users (
  id TEXT PRIMARY KEY,
  full_name TEXT,
  full_name_en TEXT,
  role TEXT CHECK (role IN ('Admin', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer', 'MedicalDirector')),
  site TEXT,
  username TEXT UNIQUE,
  password_hash TEXT,
  password_salt TEXT,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  organization_id TEXT
);

-- ---------------------------------------------------------------------------
-- 9. Partner organizations (white-label branding)
-- logo_data is a compressed data-URI (base64) so it syncs and works offline.
-- ---------------------------------------------------------------------------
CREATE TABLE organizations (
  id TEXT PRIMARY KEY,
  name_en TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  short_code TEXT NOT NULL,
  subtitle_en TEXT,
  subtitle_ar TEXT,
  primary_color TEXT NOT NULL DEFAULT '#0D47A1',
  secondary_color TEXT NOT NULL DEFAULT '#00A651',
  logo_data TEXT,
  contact_email TEXT,
  contact_phone TEXT,
  partnership_status TEXT NOT NULL DEFAULT 'Active' CHECK (partnership_status IN ('Active', 'Pilot', 'Inactive')),
  show_hope_cobrand BOOLEAN NOT NULL DEFAULT TRUE,
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 10. System settings (one row, id = 'default') plus the financial profile
-- sites_json is an array of {id, en, ar, code, enabled, camps, hospital}.
-- ---------------------------------------------------------------------------
CREATE TABLE system_settings (
  id TEXT PRIMARY KEY,
  app_name_en TEXT NOT NULL,
  app_name_ar TEXT NOT NULL,
  default_language TEXT NOT NULL DEFAULT 'ar' CHECK (default_language IN ('ar', 'en')),
  sites_json TEXT NOT NULL,
  module_clinic BOOLEAN NOT NULL DEFAULT TRUE,
  module_pharmacy BOOLEAN NOT NULL DEFAULT TRUE,
  module_lab BOOLEAN NOT NULL DEFAULT TRUE,
  module_nutrition BOOLEAN NOT NULL DEFAULT TRUE,
  module_referrals BOOLEAN NOT NULL DEFAULT TRUE,
  module_donor_report BOOLEAN NOT NULL DEFAULT TRUE,
  epidemic_alert_threshold INTEGER NOT NULL DEFAULT 5 CHECK (epidemic_alert_threshold >= 1),
  low_stock_threshold INTEGER NOT NULL DEFAULT 20 CHECK (low_stock_threshold >= 0),
  expiry_warning_days INTEGER NOT NULL DEFAULT 60 CHECK (expiry_warning_days >= 1),
  auto_sync_on_write BOOLEAN NOT NULL DEFAULT TRUE,
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  grant_code TEXT,
  primary_donor TEXT,
  total_allocated_budget REAL NOT NULL DEFAULT 0 CHECK (total_allocated_budget >= 0),
  financial_officer TEXT,
  bank_details TEXT,
  active_organization_id TEXT,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 11. Financial ledger
-- kind inflow = grant / funding received. kind expense = operational spend.
-- ---------------------------------------------------------------------------
CREATE TABLE financial_records (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('inflow', 'expense')),
  category TEXT NOT NULL,
  amount REAL NOT NULL CHECK (amount >= 0),
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  record_date DATE NOT NULL,
  site TEXT,
  organization_id TEXT,
  partner_name TEXT,
  reference_no TEXT,
  notes TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 12. Medical directives from the General Medical Director or an Admin
-- ---------------------------------------------------------------------------
CREATE TABLE medical_directives (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  target_role TEXT NOT NULL CHECK (target_role IN ('All', 'Doctor', 'Nurse', 'Pharmacist', 'Lab')),
  target_site TEXT NOT NULL,
  priority TEXT NOT NULL DEFAULT 'Normal' CHECK (priority IN ('Normal', 'Urgent', 'Emergency')),
  status TEXT NOT NULL DEFAULT 'Open' CHECK (status IN ('Open', 'Acknowledged', 'Completed')),
  author_id TEXT,
  status_note TEXT,
  acknowledged_by TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- 13. Official medical situation / supervision reports
-- ---------------------------------------------------------------------------
CREATE TABLE medical_reports (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  site TEXT NOT NULL,
  period_start TEXT,
  period_end TEXT,
  clinical_load TEXT,
  epidemic_warnings TEXT,
  drug_shortages TEXT,
  lab_turnaround TEXT,
  referral_bottlenecks TEXT,
  recommendations TEXT,
  author_id TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------------
-- Sync queue — offline writes waiting for Supabase
-- ---------------------------------------------------------------------------
CREATE TABLE sync_queue (
  id TEXT PRIMARY KEY,
  table_name TEXT NOT NULL,
  record_id TEXT NOT NULL,
  operation TEXT NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
  payload TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  synced_at TIMESTAMP,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'synced', 'error')),
  retry_count INTEGER NOT NULL DEFAULT 0,
  last_error TEXT
);

-- ---------------------------------------------------------------------------
-- Indexes
-- ---------------------------------------------------------------------------
CREATE INDEX idx_patients_name ON patients (full_name);
CREATE INDEX idx_patients_name_en ON patients (full_name_en);
CREATE INDEX idx_patients_qr ON patients (qr_code);
CREATE INDEX idx_patients_location ON patients (location);
CREATE INDEX idx_patients_updated ON patients (updated_at);

CREATE INDEX idx_visits_patient ON visits (patient_id);
CREATE INDEX idx_visits_site_date ON visits (site, visit_date);
CREATE INDEX idx_visits_icd ON visits (site, icd10_code, visit_date);
CREATE INDEX idx_visits_status ON visits (site, status);
CREATE INDEX idx_visits_updated ON visits (updated_at);

CREATE INDEX idx_lab_visit ON lab_results (visit_id);
CREATE INDEX idx_lab_pending_notify ON lab_results (notified, acknowledged);

CREATE INDEX idx_stock_site ON pharmacy_stock (site);
CREATE INDEX idx_stock_name ON pharmacy_stock (drug_name);

CREATE INDEX idx_disp_visit ON pharmacy_dispensing (visit_id);
CREATE INDEX idx_disp_drug ON pharmacy_dispensing (drug_id);
CREATE INDEX idx_disp_at ON pharmacy_dispensing (dispensed_at);

CREATE INDEX idx_nutrition_visit ON nutrition (visit_id);
CREATE INDEX idx_nutrition_status ON nutrition (nutrition_status);

CREATE INDEX idx_referrals_visit ON referrals (visit_id);
CREATE INDEX idx_referrals_status ON referrals (status);

CREATE INDEX idx_sync_status ON sync_queue (status, created_at);
CREATE INDEX idx_users_org ON users (organization_id);
CREATE INDEX idx_org_code ON organizations (short_code);
CREATE INDEX idx_org_status ON organizations (partnership_status);
CREATE INDEX idx_fin_date ON financial_records (record_date);
CREATE INDEX idx_fin_site ON financial_records (site);
CREATE INDEX idx_fin_kind ON financial_records (kind, category);
CREATE INDEX idx_fin_org ON financial_records (organization_id);
CREATE INDEX idx_directive_status ON medical_directives (status, priority);
CREATE INDEX idx_directive_target ON medical_directives (target_role, target_site);
CREATE INDEX idx_medreport_site ON medical_reports (site, created_at);

-- ---------------------------------------------------------------------------
-- Keep updated_at honest on server-side edits
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION hope_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_patients_touch BEFORE UPDATE ON patients
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_visits_touch BEFORE UPDATE ON visits
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_stock_touch BEFORE UPDATE ON pharmacy_stock
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_referrals_touch BEFORE UPDATE ON referrals
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_org_touch BEFORE UPDATE ON organizations
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_settings_touch BEFORE UPDATE ON system_settings
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_finance_touch BEFORE UPDATE ON financial_records
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_directive_touch BEFORE UPDATE ON medical_directives
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
CREATE TRIGGER trg_medreport_touch BEFORE UPDATE ON medical_reports
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();

-- Convenience view for the donor / pharmacy desk
CREATE OR REPLACE VIEW v_pharmacy_alerts AS
SELECT
  id,
  drug_name,
  site,
  quantity_available,
  min_level,
  expiry_date,
  CASE
    WHEN quantity_available <= 0 THEN 'stockout'
    WHEN expiry_date IS NOT NULL AND expiry_date < CURRENT_DATE THEN 'expired'
    WHEN quantity_available <= min_level THEN 'low'
    WHEN expiry_date IS NOT NULL AND expiry_date <= CURRENT_DATE + INTERVAL '60 days' THEN 'expiring'
    ELSE 'ok'
  END AS alert
FROM pharmacy_stock
WHERE quantity_available <= min_level
   OR (expiry_date IS NOT NULL AND expiry_date <= CURRENT_DATE + INTERVAL '60 days');

-- ---------------------------------------------------------------------------
-- Row level security.
-- Authenticated Supabase users can read and write. The anon key cannot,
-- until a pilot policy is added (see the commented block and README).
-- Run seed.sql in the SQL editor (postgres role bypasses RLS).
-- ---------------------------------------------------------------------------
ALTER TABLE patients ENABLE ROW LEVEL SECURITY;
ALTER TABLE visits ENABLE ROW LEVEL SECURITY;
ALTER TABLE lab_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE pharmacy_stock ENABLE ROW LEVEL SECURITY;
ALTER TABLE pharmacy_dispensing ENABLE ROW LEVEL SECURITY;
ALTER TABLE nutrition ENABLE ROW LEVEL SECURITY;
ALTER TABLE referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE financial_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE medical_directives ENABLE ROW LEVEL SECURITY;
ALTER TABLE medical_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE sync_queue ENABLE ROW LEVEL SECURITY;

CREATE POLICY patients_auth ON patients FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY visits_auth ON visits FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY lab_auth ON lab_results FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY stock_auth ON pharmacy_stock FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY disp_auth ON pharmacy_dispensing FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY nutrition_auth ON nutrition FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY referrals_auth ON referrals FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY users_auth ON users FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY organizations_auth ON organizations FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY settings_auth ON system_settings FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY finance_auth ON financial_records FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY directives_auth ON medical_directives FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY medreports_auth ON medical_reports FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY sync_auth ON sync_queue FOR ALL TO authenticated USING (true) WITH CHECK (true);

GRANT SELECT, INSERT, UPDATE, DELETE ON patients, visits, lab_results, pharmacy_stock,
  pharmacy_dispensing, nutrition, referrals, users, organizations, system_settings,
  financial_records, medical_directives, medical_reports, sync_queue TO authenticated;
GRANT SELECT ON v_pharmacy_alerts TO authenticated;

-- Pilot policies for the offline app when it syncs with the anon key and
-- Supabase Auth is not wired yet. Do NOT enable these on a public project.
-- The anon key is embedded in the app and anyone with it could read data.
--
-- CREATE POLICY patients_pilot ON patients FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY visits_pilot ON visits FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY lab_pilot ON lab_results FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY stock_pilot ON pharmacy_stock FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY disp_pilot ON pharmacy_dispensing FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY nutrition_pilot ON nutrition FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY referrals_pilot ON referrals FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY users_pilot ON users FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY organizations_pilot ON organizations FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY settings_pilot ON system_settings FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY finance_pilot ON financial_records FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY directives_pilot ON medical_directives FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY medreports_pilot ON medical_reports FOR ALL TO anon USING (true) WITH CHECK (true);
-- CREATE POLICY sync_pilot ON sync_queue FOR ALL TO anon USING (true) WITH CHECK (true);
-- GRANT SELECT, INSERT, UPDATE, DELETE ON patients, visits, lab_results, pharmacy_stock,
--   pharmacy_dispensing, nutrition, referrals, users, organizations, system_settings,
--   financial_records, medical_directives, medical_reports, sync_queue TO anon;

COMMIT;

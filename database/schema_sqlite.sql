-- HOPE Caravan System (HCS) V1.2
-- SQLite schema used on the device (sqflite).
-- Column names match database/schema.sql so a row can sync to Postgres.
-- quantity_available is a real column here (see the triggers below).

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS patients (
  id TEXT PRIMARY KEY,
  qr_code TEXT UNIQUE,
  full_name TEXT NOT NULL,
  full_name_en TEXT,
  age INTEGER CHECK (age IS NULL OR (age >= 0 AND age <= 120)),
  age_months INTEGER CHECK (age_months IS NULL OR (age_months >= 0 AND age_months <= 228)),
  gender TEXT CHECK (gender IN ('Male', 'Female')),
  phone TEXT,
  location TEXT,
  camp_name TEXT,
  photo_url TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_by TEXT,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS visits (
  id TEXT PRIMARY KEY,
  patient_id TEXT NOT NULL REFERENCES patients(id),
  site TEXT NOT NULL,
  visit_date TEXT NOT NULL,
  temperature REAL,
  blood_pressure TEXT,
  weight REAL,
  height REAL,
  muac REAL,
  symptoms TEXT,
  danger_signs TEXT,
  triage_score INTEGER,
  triage_color TEXT CHECK (triage_color IS NULL OR triage_color IN ('green', 'yellow', 'red')),
  diagnosis TEXT,
  icd10_code TEXT,
  treatment TEXT,
  prescription TEXT,
  lab_requests TEXT,
  doctor_id TEXT,
  notes TEXT,
  status TEXT NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting', 'consulted', 'done')),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS lab_results (
  id TEXT PRIMARY KEY,
  visit_id TEXT NOT NULL REFERENCES visits(id),
  test_type TEXT,
  result TEXT,
  unit TEXT,
  lab_tech TEXT,
  notified INTEGER NOT NULL DEFAULT 0,
  acknowledged INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS pharmacy_stock (
  id TEXT PRIMARY KEY,
  drug_name TEXT NOT NULL,
  quantity_in INTEGER NOT NULL DEFAULT 0 CHECK (quantity_in >= 0),
  quantity_out INTEGER NOT NULL DEFAULT 0 CHECK (quantity_out >= 0),
  quantity_available INTEGER NOT NULL DEFAULT 0,
  expiry_date TEXT,
  site TEXT,
  unit TEXT,
  min_level INTEGER NOT NULL DEFAULT 20 CHECK (min_level >= 0),
  batch_number TEXT,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (quantity_in >= quantity_out)
);

CREATE TABLE IF NOT EXISTS pharmacy_dispensing (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  drug_id TEXT REFERENCES pharmacy_stock(id),
  quantity INTEGER CHECK (quantity IS NULL OR quantity > 0),
  dose TEXT,
  dispensed_by TEXT,
  dispensed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS nutrition (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  muac REAL,
  weight_kg REAL,
  height_cm REAL,
  oedema INTEGER NOT NULL DEFAULT 0,
  whz REAL,
  bmiz REAL,
  bmi REAL,
  nutrition_status TEXT,
  referred_to_otp INTEGER NOT NULL DEFAULT 0,
  referred_to_sfp INTEGER NOT NULL DEFAULT 0,
  needs_inpatient INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS referrals (
  id TEXT PRIMARY KEY,
  visit_id TEXT REFERENCES visits(id),
  hospital_name TEXT,
  reason TEXT,
  status TEXT CHECK (status IN ('Pending', 'Arrived', 'Completed', 'Escalated')),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  full_name TEXT,
  full_name_en TEXT,
  role TEXT CHECK (role IN ('Admin', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer', 'MedicalDirector')),
  site TEXT,
  username TEXT UNIQUE,
  password_hash TEXT,
  password_salt TEXT,
  active INTEGER NOT NULL DEFAULT 1,
  organization_id TEXT
);

CREATE TABLE IF NOT EXISTS organizations (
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
  show_hope_cobrand INTEGER NOT NULL DEFAULT 1,
  is_primary INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS system_settings (
  id TEXT PRIMARY KEY,
  app_name_en TEXT NOT NULL,
  app_name_ar TEXT NOT NULL,
  default_language TEXT NOT NULL DEFAULT 'ar' CHECK (default_language IN ('ar', 'en')),
  sites_json TEXT NOT NULL,
  module_clinic INTEGER NOT NULL DEFAULT 1,
  module_pharmacy INTEGER NOT NULL DEFAULT 1,
  module_lab INTEGER NOT NULL DEFAULT 1,
  module_nutrition INTEGER NOT NULL DEFAULT 1,
  module_referrals INTEGER NOT NULL DEFAULT 1,
  module_donor_report INTEGER NOT NULL DEFAULT 1,
  epidemic_alert_threshold INTEGER NOT NULL DEFAULT 5 CHECK (epidemic_alert_threshold >= 1),
  low_stock_threshold INTEGER NOT NULL DEFAULT 20 CHECK (low_stock_threshold >= 0),
  expiry_warning_days INTEGER NOT NULL DEFAULT 60 CHECK (expiry_warning_days >= 1),
  auto_sync_on_write INTEGER NOT NULL DEFAULT 1,
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  grant_code TEXT,
  primary_donor TEXT,
  total_allocated_budget REAL NOT NULL DEFAULT 0 CHECK (total_allocated_budget >= 0),
  financial_officer TEXT,
  bank_details TEXT,
  active_organization_id TEXT,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS financial_records (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('inflow', 'expense')),
  category TEXT NOT NULL,
  amount REAL NOT NULL CHECK (amount >= 0),
  currency TEXT NOT NULL DEFAULT 'USD' CHECK (currency IN ('USD', 'SDG', 'EUR')),
  record_date TEXT NOT NULL,
  site TEXT,
  organization_id TEXT,
  partner_name TEXT,
  reference_no TEXT,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS medical_directives (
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
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS medical_reports (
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
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sync_queue (
  id TEXT PRIMARY KEY,
  table_name TEXT NOT NULL,
  record_id TEXT NOT NULL,
  operation TEXT NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
  payload TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  synced_at TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'synced', 'error')),
  retry_count INTEGER NOT NULL DEFAULT 0,
  last_error TEXT
);

-- Device-only key/value table (sequence counters, last sync time). Not synced.
CREATE TABLE IF NOT EXISTS meta (
  id TEXT PRIMARY KEY,
  value TEXT
);

CREATE INDEX IF NOT EXISTS idx_patients_name ON patients (full_name);
CREATE INDEX IF NOT EXISTS idx_patients_name_en ON patients (full_name_en);
CREATE INDEX IF NOT EXISTS idx_patients_qr ON patients (qr_code);
CREATE INDEX IF NOT EXISTS idx_patients_location ON patients (location);
CREATE INDEX IF NOT EXISTS idx_patients_updated ON patients (updated_at);
CREATE INDEX IF NOT EXISTS idx_visits_patient ON visits (patient_id);
CREATE INDEX IF NOT EXISTS idx_visits_site_date ON visits (site, visit_date);
CREATE INDEX IF NOT EXISTS idx_visits_icd ON visits (site, icd10_code, visit_date);
CREATE INDEX IF NOT EXISTS idx_visits_status ON visits (site, status);
CREATE INDEX IF NOT EXISTS idx_visits_updated ON visits (updated_at);
CREATE INDEX IF NOT EXISTS idx_lab_visit ON lab_results (visit_id);
CREATE INDEX IF NOT EXISTS idx_lab_pending_notify ON lab_results (notified, acknowledged);
CREATE INDEX IF NOT EXISTS idx_stock_site ON pharmacy_stock (site);
CREATE INDEX IF NOT EXISTS idx_stock_name ON pharmacy_stock (drug_name);
CREATE INDEX IF NOT EXISTS idx_disp_visit ON pharmacy_dispensing (visit_id);
CREATE INDEX IF NOT EXISTS idx_disp_drug ON pharmacy_dispensing (drug_id);
CREATE INDEX IF NOT EXISTS idx_disp_at ON pharmacy_dispensing (dispensed_at);
CREATE INDEX IF NOT EXISTS idx_nutrition_visit ON nutrition (visit_id);
CREATE INDEX IF NOT EXISTS idx_nutrition_status ON nutrition (nutrition_status);
CREATE INDEX IF NOT EXISTS idx_referrals_visit ON referrals (visit_id);
CREATE INDEX IF NOT EXISTS idx_referrals_status ON referrals (status);
CREATE INDEX IF NOT EXISTS idx_sync_status ON sync_queue (status, created_at);
CREATE INDEX IF NOT EXISTS idx_users_org ON users (organization_id);
CREATE INDEX IF NOT EXISTS idx_org_code ON organizations (short_code);
CREATE INDEX IF NOT EXISTS idx_org_status ON organizations (partnership_status);
CREATE INDEX IF NOT EXISTS idx_fin_date ON financial_records (record_date);
CREATE INDEX IF NOT EXISTS idx_fin_site ON financial_records (site);
CREATE INDEX IF NOT EXISTS idx_fin_kind ON financial_records (kind, category);
CREATE INDEX IF NOT EXISTS idx_fin_org ON financial_records (organization_id);
CREATE INDEX IF NOT EXISTS idx_directive_status ON medical_directives (status, priority);
CREATE INDEX IF NOT EXISTS idx_directive_target ON medical_directives (target_role, target_site);
CREATE INDEX IF NOT EXISTS idx_medreport_site ON medical_reports (site, created_at);

CREATE TRIGGER IF NOT EXISTS trg_stock_avail_ins
AFTER INSERT ON pharmacy_stock
BEGIN
  UPDATE pharmacy_stock
     SET quantity_available = NEW.quantity_in - NEW.quantity_out
   WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_stock_avail_upd
AFTER UPDATE OF quantity_in, quantity_out ON pharmacy_stock
BEGIN
  UPDATE pharmacy_stock
     SET quantity_available = NEW.quantity_in - NEW.quantity_out
   WHERE id = NEW.id;
END;

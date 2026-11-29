-- HOPE Caravan System (HCS) V1.2
-- Idempotent migration for an existing Supabase / PostgreSQL database.
-- Run this whole script in the SQL Editor. Safe to run more than once.
--
-- Adds:
--   organizations       partner branding
--   system_settings     manual system control + financial profile
--   financial_records   grants and operational expenses
--   users.organization_id
--
-- A brand-new project can run database/schema.sql instead. This file is for
-- a database that already has the V1.0 tables.

BEGIN;

CREATE OR REPLACE FUNCTION hope_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

ALTER TABLE users ADD COLUMN IF NOT EXISTS organization_id TEXT;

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
  show_hope_cobrand BOOLEAN NOT NULL DEFAULT TRUE,
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS system_settings (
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

CREATE TABLE IF NOT EXISTS financial_records (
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

CREATE INDEX IF NOT EXISTS idx_users_org ON users (organization_id);
CREATE INDEX IF NOT EXISTS idx_org_code ON organizations (short_code);
CREATE INDEX IF NOT EXISTS idx_org_status ON organizations (partnership_status);
CREATE INDEX IF NOT EXISTS idx_fin_date ON financial_records (record_date);
CREATE INDEX IF NOT EXISTS idx_fin_site ON financial_records (site);
CREATE INDEX IF NOT EXISTS idx_fin_kind ON financial_records (kind, category);
CREATE INDEX IF NOT EXISTS idx_fin_org ON financial_records (organization_id);

DROP TRIGGER IF EXISTS trg_org_touch ON organizations;
CREATE TRIGGER trg_org_touch BEFORE UPDATE ON organizations
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();

DROP TRIGGER IF EXISTS trg_settings_touch ON system_settings;
CREATE TRIGGER trg_settings_touch BEFORE UPDATE ON system_settings
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();

DROP TRIGGER IF EXISTS trg_finance_touch ON financial_records;
CREATE TRIGGER trg_finance_touch BEFORE UPDATE ON financial_records
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();

INSERT INTO organizations (
  id, name_en, name_ar, short_code, subtitle_en, subtitle_ar,
  primary_color, secondary_color, contact_email, contact_phone,
  partnership_status, show_hope_cobrand, is_primary
) VALUES (
  'org-hope',
  'HOPE Medical Caravan',
  'قافلة الأمل الطبية',
  'HOPE',
  'Offline register for the Darfur caravan',
  'سجل القافلة الطبية في دارفور — يعمل بدون إنترنت',
  '#0D47A1',
  '#00A651',
  'Ftoohhaja35@gmail.com',
  '+249 99 599 0007',
  'Active',
  TRUE,
  TRUE
) ON CONFLICT (id) DO NOTHING;

INSERT INTO system_settings (
  id, app_name_en, app_name_ar, default_language, sites_json,
  active_organization_id
) VALUES (
  'default',
  'HOPE Medical Caravan',
  'قافلة الأمل الطبية',
  'ar',
  '[{"id":"Tawila","en":"Tawila","ar":"طويلة","code":"TWL","enabled":true,"camps":["Tawila","Dali"],"hospital":"Tawila Rural Hospital"},{"id":"El Fasher","en":"El Fasher","ar":"الفاشر","code":"FSR","enabled":true,"camps":["Zamzam","Abu Shouk"],"hospital":"El Fasher Teaching Hospital"},{"id":"El Geneina","en":"El Geneina","ar":"الجنينة","code":"GEN","enabled":true,"camps":["Ardamata"],"hospital":"Geneina Teaching Hospital"},{"id":"Zalingei","en":"Zalingei","ar":"زالنجي","code":"ZAL","enabled":true,"camps":["Hamedia"],"hospital":"Zalingei Hospital"},{"id":"Nyala","en":"Nyala","ar":"نيالا","code":"NYL","enabled":true,"camps":["Kalma","Otash"],"hospital":"Nyala Teaching Hospital"}]',
  'org-hope'
) ON CONFLICT (id) DO NOTHING;

ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE financial_records ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS organizations_auth ON organizations;
CREATE POLICY organizations_auth ON organizations FOR ALL TO authenticated USING (true) WITH CHECK (true);
DROP POLICY IF EXISTS settings_auth ON system_settings;
CREATE POLICY settings_auth ON system_settings FOR ALL TO authenticated USING (true) WITH CHECK (true);
DROP POLICY IF EXISTS finance_auth ON financial_records;
CREATE POLICY finance_auth ON financial_records FOR ALL TO authenticated USING (true) WITH CHECK (true);

GRANT SELECT, INSERT, UPDATE, DELETE ON organizations, system_settings, financial_records TO authenticated;

-- Allow the General Medical Director role and an escalated referral status
-- on databases created before V1.2. Constraint names come from the original
-- inline CHECK clauses.
DO $$
DECLARE
  cons text;
BEGIN
  FOR cons IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'users'::regclass AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%role%'
  LOOP
    EXECUTE format('ALTER TABLE users DROP CONSTRAINT %I', cons);
  END LOOP;
  FOR cons IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'referrals'::regclass AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%status%'
  LOOP
    EXECUTE format('ALTER TABLE referrals DROP CONSTRAINT %I', cons);
  END LOOP;
END $$;

ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (
  role IS NULL OR role IN ('Admin', 'Doctor', 'Nurse', 'Pharmacist', 'Lab', 'Viewer', 'MedicalDirector')
);
ALTER TABLE referrals ADD CONSTRAINT referrals_status_check CHECK (
  status IS NULL OR status IN ('Pending', 'Arrived', 'Completed', 'Escalated')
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
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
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
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_directive_status ON medical_directives (status, priority);
CREATE INDEX IF NOT EXISTS idx_directive_target ON medical_directives (target_role, target_site);
CREATE INDEX IF NOT EXISTS idx_medreport_site ON medical_reports (site, created_at);

DROP TRIGGER IF EXISTS trg_directive_touch ON medical_directives;
CREATE TRIGGER trg_directive_touch BEFORE UPDATE ON medical_directives
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();
DROP TRIGGER IF EXISTS trg_medreport_touch ON medical_reports;
CREATE TRIGGER trg_medreport_touch BEFORE UPDATE ON medical_reports
  FOR EACH ROW EXECUTE FUNCTION hope_touch_updated_at();

ALTER TABLE medical_directives ENABLE ROW LEVEL SECURITY;
ALTER TABLE medical_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS directives_auth ON medical_directives;
CREATE POLICY directives_auth ON medical_directives FOR ALL TO authenticated USING (true) WITH CHECK (true);
DROP POLICY IF EXISTS medreports_auth ON medical_reports;
CREATE POLICY medreports_auth ON medical_reports FOR ALL TO authenticated USING (true) WITH CHECK (true);
GRANT SELECT, INSERT, UPDATE, DELETE ON medical_directives, medical_reports TO authenticated;

-- Pilot policies for the offline app when it syncs with the anon key and
-- Supabase Auth is not wired yet. Do NOT enable these on a public project.
-- The anon key is embedded in the app and anyone with it could read data.
--
-- DROP POLICY IF EXISTS organizations_pilot ON organizations;
-- CREATE POLICY organizations_pilot ON organizations FOR ALL TO anon USING (true) WITH CHECK (true);
-- DROP POLICY IF EXISTS settings_pilot ON system_settings;
-- CREATE POLICY settings_pilot ON system_settings FOR ALL TO anon USING (true) WITH CHECK (true);
-- DROP POLICY IF EXISTS finance_pilot ON financial_records;
-- CREATE POLICY finance_pilot ON financial_records FOR ALL TO anon USING (true) WITH CHECK (true);
-- DROP POLICY IF EXISTS directives_pilot ON medical_directives;
-- CREATE POLICY directives_pilot ON medical_directives FOR ALL TO anon USING (true) WITH CHECK (true);
-- DROP POLICY IF EXISTS medreports_pilot ON medical_reports;
-- CREATE POLICY medreports_pilot ON medical_reports FOR ALL TO anon USING (true) WITH CHECK (true);
-- GRANT SELECT, INSERT, UPDATE, DELETE ON organizations, system_settings, financial_records,
--   medical_directives, medical_reports TO anon;

COMMIT;

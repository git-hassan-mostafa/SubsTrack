-- ============================================================
-- HOW TO CHANGE THIS SCRIPT (READ FIRST)
--
-- This file is the FULL schema AND the migration. Every statement is
-- idempotent, so re-running the whole file on a live database is safe and
-- brings it up to date. There are no separate migration files.
--
-- SHAPE OF A TABLE — every table is declared in two steps:
--        CREATE TABLE IF NOT EXISTS <table> ();              -- empty shell
--        ALTER TABLE <table> ADD COLUMN IF NOT EXISTS ...;   -- one per column
--    So a column is declared exactly ONE way whether the table is brand new or
--    already live: there is no CREATE TABLE column list to keep in sync with a
--    separate list of later ALTERs, and every column self-heals on re-run.
--
--  * New table          → CREATE TABLE IF NOT EXISTS <table> (); then its
--    column ALTERs, then its constraints / indexes (IF NOT EXISTS).
--
--  * New column         → append ONE line to that table's column block:
--        ALTER TABLE <table> ADD COLUMN IF NOT EXISTS <col> <type> [DEFAULT ...];
--    Keeping it under its own table (not in one section at the bottom) means
--    views, policies and triggers further down always see it.
--    NOT NULL requires a DEFAULT — existing rows must get a value.
--
--  * A single-column CHECK / UNIQUE / REFERENCES (FK) → put it on the ADD COLUMN
--    line itself, prefixed with `CONSTRAINT <name>` when the name matters.
--    A table-level constraint (multi-column CHECK / UNIQUE / FK) cannot ride on
--    an ADD COLUMN, so add it to that table's "Table-level constraints" DO block:
--        IF NOT EXISTS (SELECT 1 FROM pg_constraint
--                       WHERE conrelid = '<table>'::regclass AND conname = '<name>')
--        THEN ALTER TABLE <table> ADD CONSTRAINT <name> ...; END IF;
--    Guarded means EDITING an existing constraint is NOT picked up on a live
--    database — declare the new one here under a NEW name, and drop the old one
--    by name in migration.sql.
--
--  * THIS FILE ONLY ADDS. It must run clean on a FRESH database, so anything a
--    fresh database cannot do — DROP a column/constraint/index/function, RENAME,
--    change a TYPE, or UPDATE existing rows — belongs in migration.sql, which
--    runs FIRST. Dropping a column → delete its ADD COLUMN line here and append
--    the DROP to migration.sql. Renaming or retyping touches BOTH files: the new
--    shape here, the one-off ALTER there. The offline mirror does NOT reconcile
--    any of this — an old install keeps a harmless stale column.
--
--  * Mirror every column change in the offline client's table descriptor
--    (SubsTrack/src/core/offline/db/tables.ts) or the native app won't store or
--    sync it. That side self-heals the same way (ADD COLUMN on next app start).
--
--  ORDER MATTERS: an inline REFERENCES needs its target table to already exist,
--  so tables stay in dependency order (tenants → branches → …).
-- ============================================================

-- ============================================================
-- EXTENSIONS
-- ============================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
-- The WhatsApp send queue is woken every minute by pg_cron through pg_net.
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

-- ============================================================
-- TIER PLANS — REMOVED
-- Pricing is now per-service-line, per-tenant: tenants.plan_allowance and
-- tenants.price_per_plan_usd, with tenants.customer_allowance a second cap on
-- the people themselves. Raised by the SaaS owner or by accepting a
-- customer_requests row. The teardown lives at the end of the TENANTS block,
-- because tier_plans cannot be dropped until tenants.tier_id lets go of it.
-- ============================================================

-- ============================================================
-- APP OPTIONS
-- Global key/value config shared across ALL tenants (NOT tenant-scoped).
-- Managed by the SaaS owner via the SuperAdminWeb "Options" page (service role).
-- The SubsTrack mobile app reads these via RLS (authenticated SELECT only);
-- it never writes. Example: 'LiraRate' = default USD→LBP rate seeded onto
-- each new tenant's auto-created Lebanese Pound (LBP) currency.
-- ============================================================

CREATE TABLE IF NOT EXISTS app_options ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE app_options ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE app_options ADD COLUMN IF NOT EXISTS key TEXT NOT NULL UNIQUE;
ALTER TABLE app_options ADD COLUMN IF NOT EXISTS value TEXT;
ALTER TABLE app_options ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE app_options ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE app_options ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Seed default global options. Idempotent via ON CONFLICT — re-runs of the
-- script preserve any value edited later via SuperAdminWeb. 'LiraRate' is the
-- default USD→LBP exchange rate (units of LBP per 1 USD) applied to each new
-- tenant's auto-created LBP currency.
INSERT INTO app_options (key, value, description) VALUES
    ('LiraRate', '89000', 'Default USD→LBP exchange rate (LBP per 1 USD) seeded onto each new tenant''s Lebanese Pound currency.'),
    ('SupportWhatsAppNumber', '', 'Owner WhatsApp number in international format (digits only, e.g. 9613123456). Used by the "request more customers" flow and the login screen''s "Get help" and "Contact us" links.'),
    ('CustomerPortalUrl', '', 'Base URL of the customer portal web app, no trailing slash (e.g. https://portal.example.com). The app builds a customer''s link as {this}/{customers.id}. Blank hides the portal fields in the customer form.'),
    ('WhatsAppAppId', '', 'Meta App ID used by the WhatsApp Embedded Signup page. Public value. Blank hides the WhatsApp Cloud API feature everywhere.'),
    ('WhatsAppConfigId', '', 'Meta "Facebook Login for Business" configuration ID for WhatsApp Embedded Signup. Public value.'),
    ('WhatsAppConnectUrl', '', 'Full URL of the Sijil web page that runs Embedded Signup, e.g. https://app.example.com/whatsapp-connect. Its domain must be allowed in the Meta app settings.'),
    ('WebsiteUrl', '', 'Base URL of the Sijil website, no trailing slash (e.g. https://sijil.example.com). The apps link to {this}/privacy/, {this}/terms/ and {this}/delete-account/. Blank hides those links.'),
    ('MinClientVersion', '', 'Lowest CLIENT_VERSION (Shared clientVersion.ts) allowed to keep working. An older phone stops syncing and shows "Update needed"; an older web tab asks to reload. Blank = no limit.'),
    ('AppDownloadUrl', '', 'Where an outdated phone gets the new app build (Play Store page or APK link). Used by the "Update needed" screen when no OTA update is available.'),
    ('Package300Usd', '', 'Monthly price in USD of the 300-customer package (300 customers, 300 service lines). Shown on the tenant Organization settings and filled in by the SuperAdminWeb tenant form. Blank = "Ask for price". The website pricing cards read it live too.'),
    ('Package500Usd', '', 'Monthly price in USD of the 500-customer package (500 customers, 500 service lines). Shown on the tenant Organization settings and filled in by the SuperAdminWeb tenant form. Blank = "Ask for price". The website pricing cards read it live too.'),
    ('Package1000Usd', '', 'Monthly price in USD of the 1000-customer package (1000 customers, 1000 service lines). Shown on the tenant Organization settings and filled in by the SuperAdminWeb tenant form. Blank = "Ask for price". The website pricing cards read it live too.')
ON CONFLICT (key) DO NOTHING;

-- ============================================================
-- TENANTS
-- Managed only by the SaaS owner: SuperAdminWeb or the
-- `create-tenant` Edge Function called with the service-role key.
-- The SubsTrack mobile app never writes to this table.
-- ============================================================

CREATE TABLE IF NOT EXISTS tenants ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE tenants ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS name TEXT NOT NULL UNIQUE;
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS tenant_code TEXT NOT NULL UNIQUE
    CHECK (tenant_code ~ '^[a-z0-9]+$');
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;

-- Owner-only cap on ACTIVE customers; 20 = start and floor (MIN_CUSTOMER_ALLOWANCE), gotcha #149.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS customer_allowance INT NOT NULL DEFAULT 20;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_tenants_customer_allowance_min_v2'
    ) THEN
        ALTER TABLE tenants ADD CONSTRAINT chk_tenants_customer_allowance_min_v2
            CHECK (customer_allowance >= 20);
    END IF;
END $$;

-- How many ACTIVE service lines (customer_plans) this tenant may hold. Owner-only,
-- same guard, and never below customer_allowance — see the DO block under it.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS plan_allowance INT NOT NULL DEFAULT 20;

-- Multi-column, so it cannot ride on the ADD COLUMN above. A live database must
-- lift its tenants over this floor FIRST — see migration.sql.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_tenants_plan_allowance_floor'
    ) THEN
        ALTER TABLE tenants ADD CONSTRAINT chk_tenants_plan_allowance_floor
            CHECK (plan_allowance >= customer_allowance);
    END IF;
END $$;

-- USD charged per ACTIVE SERVICE LINE per month. Owner-only, same guard.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS price_per_plan_usd NUMERIC(10,4) NOT NULL DEFAULT 0.15
    CONSTRAINT chk_tenants_price_per_plan CHECK (price_per_plan_usd >= 0);

-- How the bill is worked out (BillingService.monthlyAmountUsd); owner-only, same guard.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS pricing_model TEXT NOT NULL DEFAULT 'per_line'
    CONSTRAINT chk_tenants_pricing_model CHECK (pricing_model IN ('per_line', 'package', 'unlimited'));

-- The monthly USD price of a package or unlimited plan; owner-only, same guard.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS fixed_price_usd NUMERIC(10,2)
    CONSTRAINT chk_tenants_fixed_price CHECK (fixed_price_usd >= 0);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_tenants_fixed_price_set'
    ) THEN
        ALTER TABLE tenants ADD CONSTRAINT chk_tenants_fixed_price_set
            CHECK (pricing_model = 'per_line' OR fixed_price_usd IS NOT NULL);
    END IF;
END $$;

-- Owner-only switch that lets this tenant connect WhatsApp. Same guard.
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS whatsapp_enabled BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE tenants ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE tenants ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();


-- ============================================================
-- CUSTOMER REQUESTS
-- A tenant admin asks the SaaS owner for more customers, more service lines, or
-- both — one row carries both asks, either of which may be 0. Exactly ONE
-- pending row per tenant (partial unique index below); the admin may edit or
-- cancel it while pending. Accepting raises BOTH allowances via
-- accept_customer_request(), which is the only way those writes happen together.
-- A separate table rather than columns on tenants, because the admin must be
-- able to write the request but must NEVER touch the allowance, and RLS is
-- row-level, not column-level.
-- Deliberately NOT mirrored offline — see docs/offline.md.
-- ============================================================

CREATE TABLE IF NOT EXISTS customer_requests ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_customer_requests_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS requested_count INT NOT NULL DEFAULT 0
    CONSTRAINT chk_customer_requests_count CHECK (requested_count >= 0);
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS granted_count INT
    CONSTRAINT chk_customer_requests_granted CHECK (granted_count IS NULL OR granted_count >= 0);
-- Extra SERVICE LINES asked for in the same breath. Nullable rather than
-- NOT NULL DEFAULT 0 so a row raised before the two-limit change still reads as
-- "asked for nothing here", and one request can move either limit or both.
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS requested_plans INT
    CONSTRAINT chk_customer_requests_plans_min CHECK (requested_plans IS NULL OR requested_plans >= 0);
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS granted_plans INT
    CONSTRAINT chk_customer_requests_granted_plans CHECK (granted_plans IS NULL OR granted_plans >= 0);
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending'
    CONSTRAINT chk_customer_requests_status CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled'));
-- Actor ids are unconstrained UUIDs like audit_logs.actor_user_id — users does
-- not exist yet at this point in the script.
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS requested_by UUID;
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS decided_by UUID;
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS decided_at TIMESTAMPTZ;
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE customer_requests ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

-- The ten-row minimum binds the TOTAL, so a request asking only for more service
-- lines is not refused. A live database drops the old single-column
-- chk_customer_requests_min — see migration.sql.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_customer_requests_total_min'
    ) THEN
        ALTER TABLE customer_requests ADD CONSTRAINT chk_customer_requests_total_min
            CHECK (requested_count + COALESCE(requested_plans, 0) >= 10);
    END IF;
END $$;

-- Exactly one pending request per tenant. Partial, because the uniqueness only
-- applies while the row is pending — a tenant may have many decided rows.
CREATE UNIQUE INDEX IF NOT EXISTS uq_customer_requests_one_pending
    ON customer_requests (tenant_id)
    WHERE status = 'pending';

-- SuperAdminWeb renders every tenant's pending pill in one pass.
CREATE INDEX IF NOT EXISTS idx_customer_requests_pending
    ON customer_requests (tenant_id, status);

-- ============================================================
-- TENANT SETTINGS
-- Per-tenant key/value config — the tenant-scoped twin of app_options
-- (which is global and SuperAdminWeb-owned). Written in-app by admins from
-- Admin → Tenant Settings, read by every member of the tenant.
-- Example: 'UnpaidStartRule' = when a month turns unpaid ('month_start'
-- on the 1st, or 'customer_start_day' on the line's start day-of-month).
-- ============================================================

CREATE TABLE IF NOT EXISTS tenant_settings ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_tenant_settings_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS key TEXT NOT NULL;
ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS value TEXT;
ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE tenant_settings ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- One row per key per tenant. Also the natural key the offline mirror hashes
-- into a deterministic id, so two devices creating the same setting converge.
CREATE UNIQUE INDEX IF NOT EXISTS uq_tenant_settings_key
    ON tenant_settings (tenant_id, key);

CREATE INDEX IF NOT EXISTS idx_tenant_settings_tenant_id
    ON tenant_settings (tenant_id);

-- ============================================================
-- CURRENCIES
-- Per-tenant supported non-USD currencies with current rate.
-- USD is the implicit base — never stored as a row.
-- active = false hides the currency from new selections but preserves history.
-- ============================================================

CREATE TABLE IF NOT EXISTS currencies ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE currencies ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_currencies_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS code TEXT NOT NULL
    CONSTRAINT chk_currency_code_format CHECK (code ~ '^[A-Z]{2,8}$' AND code <> 'USD');
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS symbol TEXT;
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS rate_per_usd NUMERIC(20,8) NOT NULL
    CHECK (rate_per_usd > 0);
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS decimals INTEGER NOT NULL DEFAULT 2
    CHECK (decimals BETWEEN 0 AND 6);
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE currencies ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_currencies_code_tenant
    ON currencies (tenant_id, code);

CREATE INDEX IF NOT EXISTS idx_currencies_tenant_id
    ON currencies (tenant_id);

-- ============================================================
-- BRANCHES
-- Multi-location support. A tenant can have zero, one, or many branches.
-- Zero branches = single-location tenant (branch_id NULL everywhere).
-- Soft-delete via active = false (records keep their branch_id references).
-- ============================================================

CREATE TABLE IF NOT EXISTS branches ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE branches ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE branches ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_branches_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE branches ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE branches ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE branches ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE branches ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_branches_name_tenant
    ON branches (tenant_id, name);

CREATE INDEX IF NOT EXISTS idx_branches_tenant_id
    ON branches (tenant_id);

-- ============================================================
-- USERS
-- App-level user records. id mirrors auth.users.id.
-- Each tenant has exactly one superadmin (enforced by uq_users_superadmin_per_tenant).
-- Only active users can log in.
-- Display currency preference is stored client-side in AsyncStorage (no DB column).
-- ============================================================

CREATE TABLE IF NOT EXISTS users ();

-- ---- Columns --------------------------------------------------------------

-- No DEFAULT: id mirrors auth.users.id, always supplied by the caller.
ALTER TABLE users ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY;
ALTER TABLE users ADD COLUMN IF NOT EXISTS username TEXT NOT NULL;
ALTER TABLE users ADD COLUMN IF NOT EXISTS full_name TEXT NOT NULL;
ALTER TABLE users ADD COLUMN IF NOT EXISTS phone_number TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'user'
    CHECK (role IN ('superadmin', 'admin', 'user'));
ALTER TABLE users ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_users_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Branch assignment. NULL = tenant-wide admin (sees all branches).
-- App-level rule (UserService.validate): role = 'user' requires a branch
-- once the tenant has >= 1 branch. Not enforced by DB CHECK because it
-- depends on a count from another table.
ALTER TABLE users ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_users_branch REFERENCES branches(id) ON DELETE SET NULL;

ALTER TABLE users ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE users ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_users_username_tenant
    ON users (username, tenant_id);

-- Enforces one superadmin per tenant at the DB level
CREATE UNIQUE INDEX IF NOT EXISTS uq_users_superadmin_per_tenant
    ON users (tenant_id)
    WHERE role = 'superadmin';

CREATE INDEX IF NOT EXISTS idx_users_tenant_id
    ON users (tenant_id);

-- ============================================================
-- PLANS
-- Customer subscription packages defined per tenant.
-- ============================================================

CREATE TABLE IF NOT EXISTS plans ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE plans ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE plans ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE plans ADD COLUMN IF NOT EXISTS price NUMERIC(20,8)
    CHECK (price IS NULL OR price > 0);
ALTER TABLE plans ADD COLUMN IF NOT EXISTS is_custom_price BOOLEAN NOT NULL DEFAULT FALSE;

-- Number of months this plan covers per payment (1 = monthly, 3 = quarterly, etc.)
-- Multi-month plans must have a fixed bundle price (is_custom_price must be FALSE).
ALTER TABLE plans ADD COLUMN IF NOT EXISTS duration_months INTEGER NOT NULL DEFAULT 1
    CHECK (duration_months >= 1);

-- Currency of the stored price. NULL = USD (the base currency).
-- ON DELETE RESTRICT: cannot drop a currency referenced by a plan.
ALTER TABLE plans ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_plans_currency REFERENCES currencies(id) ON DELETE RESTRICT;

ALTER TABLE plans ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_plans_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Branch this plan belongs to. NULL = SHARED catalog item (available at every branch).
-- This is the OPPOSITE semantic of customers.branch_id (where NULL = unassigned/hidden).
ALTER TABLE plans ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_plans_branch REFERENCES branches(id) ON DELETE SET NULL;

ALTER TABLE plans ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE plans ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- A usage plan bills fee + units × unit price, each month priced in plan_price_changes.
ALTER TABLE plans ADD COLUMN IF NOT EXISTS billing_type TEXT NOT NULL DEFAULT 'fixed'
    CONSTRAINT chk_plans_billing_type CHECK (billing_type IN ('fixed', 'usage'));
ALTER TABLE plans ADD COLUMN IF NOT EXISTS usage_entry TEXT
    CONSTRAINT chk_plans_usage_entry CHECK (usage_entry IS NULL OR usage_entry IN ('reading', 'direct'));
ALTER TABLE plans ADD COLUMN IF NOT EXISTS unit_name TEXT;
ALTER TABLE plans ADD COLUMN IF NOT EXISTS fee_name TEXT;
ALTER TABLE plans ADD COLUMN IF NOT EXISTS high_usage_percent NUMERIC(10,2)
    CONSTRAINT chk_plans_high_usage_percent CHECK (high_usage_percent IS NULL OR high_usage_percent > 0);

-- Default for NEW lines on this plan; set_plan_prepaid() is the only later change.
ALTER TABLE plans ADD COLUMN IF NOT EXISTS prepaid BOOLEAN NOT NULL DEFAULT FALSE;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- A fixed plan has a price unless custom-priced; a usage plan has none and lasts one month.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'plans'::regclass AND conname = 'chk_plan_price_by_type'
    ) THEN
        ALTER TABLE plans ADD CONSTRAINT chk_plan_price_by_type
            CHECK (
                (billing_type = 'fixed'
                    AND usage_entry IS NULL
                    AND ((is_custom_price = FALSE AND price IS NOT NULL)
                         OR (is_custom_price = TRUE AND price IS NULL)))
                OR
                (billing_type = 'usage'
                    AND usage_entry IS NOT NULL
                    AND is_custom_price = FALSE
                    AND price IS NULL
                    AND duration_months = 1)
            );
    END IF;

    -- Multi-month plans cannot have custom pricing (bundle price must be fixed).
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'plans'::regclass AND conname = 'chk_multi_month_requires_fixed_price'
    ) THEN
        ALTER TABLE plans ADD CONSTRAINT chk_multi_month_requires_fixed_price
            CHECK (duration_months = 1 OR is_custom_price = FALSE);
    END IF;
END $$;

-- Uniqueness allows the same plan name across branches (NULLs compare unequal in PG unique).
-- Example: "Basic" shared (branch_id NULL) AND "Basic" Beirut (branch_id X) coexist.
CREATE UNIQUE INDEX IF NOT EXISTS uq_plans_name_tenant_branch
    ON plans (tenant_id, branch_id, name);

CREATE INDEX IF NOT EXISTS idx_plans_tenant_id
    ON plans (tenant_id);

CREATE INDEX IF NOT EXISTS idx_plans_branch_id
    ON plans (branch_id);

-- ============================================================
-- CUSTOMERS
-- Soft-delete only. Hard deletes are NEVER performed.
-- cancelled_at records when a customer was deactivated.
-- ============================================================

CREATE TABLE IF NOT EXISTS customers ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE customers ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE customers ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS phone_number TEXT;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS address TEXT;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS area TEXT;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS notes TEXT;

-- Optional Google Maps share link pasted by staff. Stored raw (not parsed
-- into coordinates) — the collector re-opens it to get directions.
ALTER TABLE customers ADD COLUMN IF NOT EXISTS location_url TEXT;

ALTER TABLE customers ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS is_regular BOOLEAN NOT NULL DEFAULT TRUE;

-- NOTE: a customer's plan(s) now live in the customer_plans table (one row
-- per service line). customers.plan_id was removed — see customer_plans below.
ALTER TABLE customers ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_customers_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Branch this customer belongs to. NULL = UNASSIGNED — visible ONLY to
-- tenant-wide admins (users with users.branch_id IS NULL). Branch-scoped
-- users do not see unassigned customers.
ALTER TABLE customers ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_customers_branch REFERENCES branches(id) ON DELETE SET NULL;

ALTER TABLE customers ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE customers ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Customer portal (the read-only web view a customer opens themselves).
-- The link carries no secret of its own: it is {CustomerPortalUrl}/{customers.id},
-- built at runtime, so there is no code column to store and none to rotate.
-- Access is gated by portal_password alone, which is why portal_enabled is the
-- off switch. The password is PLAIN TEXT on purpose - staff must read it back to
-- a customer who forgot it, and must be able to set it with no connection. It is
-- therefore kept out of the audit trail (IGNORED_FIELDS in
-- src/core/audit/buildAuditRow.ts) and is never returned by the portal endpoint.
ALTER TABLE customers ADD COLUMN IF NOT EXISTS portal_password TEXT;
ALTER TABLE customers ADD COLUMN IF NOT EXISTS portal_enabled BOOLEAN NOT NULL DEFAULT FALSE;

-- Label + list filter only: hides nothing, gates no collection; admins set it.
ALTER TABLE customers ADD COLUMN IF NOT EXISTS assigned_user_id UUID
    CONSTRAINT fk_customers_assigned_user REFERENCES users(id) ON DELETE SET NULL;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- cancelled_at must be set when and only when active = false
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'customers'::regclass AND conname = 'chk_customer_cancelled_consistency'
    ) THEN
        ALTER TABLE customers ADD CONSTRAINT chk_customer_cancelled_consistency
            CHECK (
                (active = TRUE  AND cancelled_at IS NULL)
                OR
                (active = FALSE AND cancelled_at IS NOT NULL)
            );
    END IF;

    -- the portal cannot be switched on without a password to gate it
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'customers'::regclass AND conname = 'chk_customer_portal_consistency'
    ) THEN
        ALTER TABLE customers ADD CONSTRAINT chk_customer_portal_consistency
            CHECK (portal_enabled = FALSE OR portal_password IS NOT NULL);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_customers_tenant_id
    ON customers (tenant_id);

CREATE INDEX IF NOT EXISTS idx_customers_active
    ON customers (tenant_id, active);

CREATE INDEX IF NOT EXISTS idx_customers_branch_id
    ON customers (branch_id);

CREATE INDEX IF NOT EXISTS idx_customers_assigned_user
    ON customers (tenant_id, assigned_user_id)
    WHERE assigned_user_id IS NOT NULL;

-- ============================================================
-- CUSTOMER PORTAL LOCKOUTS
-- Brute-force guard for the public `customer-portal` Edge Function. The portal
-- link is the customer's id and the password is human-chosen (so it is short),
-- which makes throttling the only real control on that endpoint.
--
-- Deliberately NOT tenant-scoped and NOT mirrored: it is written by the service
-- role on every failed login, so putting it in the sync engine would push a
-- counter around the network and let an offline device clobber a live lockout.
-- It is absent from src/core/offline/db/tables.ts and from PUSH_WAVES on purpose.
--
-- RLS is enabled with NO POLICY AT ALL — the "absence of a policy = service_role
-- only" idiom already used by app_options writes and the audit trail.
-- ============================================================

CREATE TABLE IF NOT EXISTS customer_portal_lockouts ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE customer_portal_lockouts ADD COLUMN IF NOT EXISTS customer_id UUID PRIMARY KEY
    CONSTRAINT fk_customer_portal_lockouts_customer REFERENCES customers(id) ON DELETE CASCADE;
ALTER TABLE customer_portal_lockouts ADD COLUMN IF NOT EXISTS failed_count INT NOT NULL DEFAULT 0
    CONSTRAINT chk_customer_portal_lockouts_count CHECK (failed_count >= 0);
ALTER TABLE customer_portal_lockouts ADD COLUMN IF NOT EXISTS first_failed_at TIMESTAMPTZ;
ALTER TABLE customer_portal_lockouts ADD COLUMN IF NOT EXISTS locked_until TIMESTAMPTZ;
ALTER TABLE customer_portal_lockouts ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ============================================================
-- CUSTOMER PLANS (service lines)
-- One row per plan a customer is subscribed to. A customer can hold
-- several lines (e.g. an ISP customer with internet + IPTV), each paid
-- independently. Each line owns its own start_date / cancelled_at so
-- services can begin and end on different dates. plan_id may be NULL for
-- a custom / occasional line (ad-hoc amounts, no fixed plan).
-- Soft-delete only via active = false + cancelled_at.
-- ============================================================

CREATE TABLE IF NOT EXISTS customer_plans ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS customer_id UUID NOT NULL
    CONSTRAINT fk_customer_plans_customer REFERENCES customers(id) ON DELETE CASCADE;

-- The plan this line is on. NULL = custom/occasional (ad-hoc amounts).
-- ON DELETE SET NULL: dropping a plan leaves the line plan-less, history intact.
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS plan_id UUID
    CONSTRAINT fk_customer_plans_plan REFERENCES plans(id) ON DELETE SET NULL;

ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS start_date DATE NOT NULL;
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ;
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_customer_plans_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- A privately negotiated price for THIS line only, replacing the plan's price.
-- NULL = charge the plan's price (or ask, on a custom-price / plan-less line).
-- Single-month lines only: a multi-month plan's price is a bundle, so the
-- override is refused in CustomerPlanService (a CHECK cannot see plans.duration_months).
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS custom_price NUMERIC(20,8)
    CHECK (custom_price IS NULL OR custom_price > 0);

-- Currency of custom_price. NULL = USD, as everywhere.
-- ON DELETE RESTRICT: soft-delete a currency (active = false) instead.
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS custom_currency_id UUID
    REFERENCES currencies(id) ON DELETE RESTRICT;

-- Meter of a usage line billed by reading; start_reading = the reading at installation.
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS meter_number TEXT;
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS start_reading NUMERIC(20,4)
    CONSTRAINT chk_customer_plans_start_reading CHECK (start_reading IS NULL OR start_reading >= 0);

-- A prepaid line's month with no money owes nothing ("No service", month-grid.md).
ALTER TABLE customer_plans ADD COLUMN IF NOT EXISTS prepaid BOOLEAN NOT NULL DEFAULT FALSE;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- cancelled_at must be set when and only when active = false
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'customer_plans'::regclass
          AND conname = 'chk_customer_plan_cancelled_consistency'
    ) THEN
        ALTER TABLE customer_plans ADD CONSTRAINT chk_customer_plan_cancelled_consistency
            CHECK (
                (active = TRUE  AND cancelled_at IS NULL)
                OR
                (active = FALSE AND cancelled_at IS NOT NULL)
            );
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_customer_plans_customer_id
    ON customer_plans (customer_id);

CREATE INDEX IF NOT EXISTS idx_customer_plans_tenant_id
    ON customer_plans (tenant_id);

CREATE INDEX IF NOT EXISTS idx_customer_plans_plan_id
    ON customer_plans (plan_id);

-- Auto-update updated_at on any row change
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_customers_updated_at
    BEFORE UPDATE ON customers
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_customer_plans_updated_at
    BEFORE UPDATE ON customer_plans
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_currencies_updated_at
    BEFORE UPDATE ON currencies
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_branches_updated_at
    BEFORE UPDATE ON branches
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_app_options_updated_at
    BEFORE UPDATE ON app_options
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- Server-authoritative updated_at on the remaining synced tables. Drives the
-- offline client's incremental pull (WHERE updated_at > cursor) and is immune to
-- client clock skew — see docs/offline.md.
CREATE OR REPLACE TRIGGER trg_customer_requests_updated_at
    BEFORE UPDATE ON customer_requests
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_tenants_updated_at
    BEFORE UPDATE ON tenants
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- Second lock on the billing columns. The first is the absence of any UPDATE
-- policy on tenants; this one survives an accidental CREATE POLICY. It tests
-- the ROLE, never auth.uid(): SECURITY DEFINER swaps the role but keeps the
-- JWT, so a uid test refuses the two RPCs that are meant to write here.
CREATE OR REPLACE FUNCTION guard_tenant_billing_columns()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
BEGIN
    IF current_user IN ('authenticated', 'anon')
       AND (NEW.customer_allowance IS DISTINCT FROM OLD.customer_allowance
            OR NEW.plan_allowance IS DISTINCT FROM OLD.plan_allowance
            OR NEW.price_per_plan_usd IS DISTINCT FROM OLD.price_per_plan_usd
            OR NEW.pricing_model IS DISTINCT FROM OLD.pricing_model
            OR NEW.fixed_price_usd IS DISTINCT FROM OLD.fixed_price_usd
            OR NEW.whatsapp_enabled IS DISTINCT FROM OLD.whatsapp_enabled)
    THEN
        RAISE EXCEPTION 'The limits, the price and whatsapp_enabled are owner-only';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_tenants_guard_billing
    BEFORE UPDATE ON tenants
    FOR EACH ROW
    EXECUTE FUNCTION guard_tenant_billing_columns();

CREATE OR REPLACE TRIGGER trg_tenant_settings_updated_at
    BEFORE UPDATE ON tenant_settings
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_plans_updated_at
    BEFORE UPDATE ON plans
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- sales / charges / collections updated_at triggers are defined at the end of
-- this file, after those tables exist.

-- ============================================================
-- PRODUCTS
-- One-off sellable items (routers, supplements, installation fees…).
-- Distinct from `plans` (recurring subscriptions). Soft-delete via
-- active = false — preserves sale history when a product is retired.
-- Branch semantics mirror plans: branch_id IS NULL = SHARED catalog item.
-- ============================================================

CREATE TABLE IF NOT EXISTS products ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE products ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE products ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_products_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- NULL = SHARED (visible to every branch). NOT NULL = scoped to one branch.
ALTER TABLE products ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_products_branch REFERENCES branches(id) ON DELETE SET NULL;

ALTER TABLE products ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE products ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS price NUMERIC(20,8) NOT NULL CHECK (price > 0);

-- Currency the price is stored in. NULL = USD (the base).
ALTER TABLE products ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_products_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- What the product COSTS to buy (the default that pre-fills a restock), as
-- opposed to `price` above, which is what it sells for. NULL = unknown, and a
-- restock then simply records no cost. Live like `price`, never frozen — each
-- restock freezes its own cost onto the stock_movements row.
ALTER TABLE products ADD COLUMN IF NOT EXISTS cost_price NUMERIC(20,8)
    CHECK (cost_price IS NULL OR cost_price > 0);

-- Currency of cost_price. NULL = USD. (`currency_id` above is the SELLING
-- currency, so the cost needs its own.)
ALTER TABLE products ADD COLUMN IF NOT EXISTS cost_currency_id UUID
    CONSTRAINT fk_products_cost_currency REFERENCES currencies(id) ON DELETE RESTRICT;

ALTER TABLE products ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE products ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE products ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Same-name uniqueness rules as plans: shared + branch-specific can coexist
-- because NULLs compare unequal in a Postgres unique index.
CREATE UNIQUE INDEX IF NOT EXISTS uq_products_name_tenant_branch
    ON products (tenant_id, branch_id, name);

CREATE INDEX IF NOT EXISTS idx_products_tenant_id
    ON products (tenant_id);

CREATE INDEX IF NOT EXISTS idx_products_branch_id
    ON products (branch_id);

CREATE OR REPLACE TRIGGER trg_products_updated_at
    BEFORE UPDATE ON products
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- ============================================================
-- SERVICES
-- The price list of LABOUR a tenant sells: installation, a repair visit, a
-- router setup. The twin of `products` for work instead of goods, so it carries
-- NO stock ledger and NO cost columns — nothing is bought, so nothing is an
-- expense (staff pay is typed by hand under the `salaries` expense category).
-- A service is sold as a LINE ON A SALE (sale_items.line_type = 'service'), so
-- every money figure in the app counts it through the sale header already.
-- A one-off job that is not worth listing here needs no row at all — the sale
-- form can type its name straight onto the line.
-- Soft-delete via active = false; branch_id IS NULL = SHARED, like products.
-- ============================================================

CREATE TABLE IF NOT EXISTS services ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE services ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE services ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_services_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- NULL = SHARED (visible to every branch). NOT NULL = scoped to one branch.
ALTER TABLE services ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_services_branch REFERENCES branches(id) ON DELETE SET NULL;

ALTER TABLE services ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE services ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE services ADD COLUMN IF NOT EXISTS price NUMERIC(20,8) NOT NULL CHECK (price > 0);

-- Currency the price is stored in. NULL = USD (the base).
ALTER TABLE services ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_services_currency REFERENCES currencies(id) ON DELETE RESTRICT;

ALTER TABLE services ADD COLUMN IF NOT EXISTS active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE services ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE services ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Same-name uniqueness rules as products: shared + branch-specific can coexist
-- because NULLs compare unequal in a Postgres unique index.
CREATE UNIQUE INDEX IF NOT EXISTS uq_services_name_tenant_branch
    ON services (tenant_id, branch_id, name);

CREATE INDEX IF NOT EXISTS idx_services_tenant_id
    ON services (tenant_id);

CREATE INDEX IF NOT EXISTS idx_services_branch_id
    ON services (branch_id);

CREATE OR REPLACE TRIGGER trg_services_updated_at
    BEFORE UPDATE ON services
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- ============================================================
-- SALES (header)
-- Ledger of one-off product sales — the HEADER of a sale. Customer is OPTIONAL
-- (walk-in supported). A sale holds one OR MORE items — products, services, or
-- both — each a row in the sale_items child table. The header
-- carries the single sale-wide currency + frozen rate and the summed total.
-- It holds NO money received and NO custody: what is OWED for a sale is its
-- charges row and what was COLLECTED is a collections row, so the sale document
-- only ever says what was sold. items_summary, total_amount and
-- rate_per_usd_snapshot are frozen at write time and never recomputed.
-- Soft-void only — historical totals stay accurate.
-- One currency per sale: every line's unit_amount is in currency_id.
-- ============================================================

CREATE TABLE IF NOT EXISTS sales ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE sales ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE sales ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_sales_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Branch where the sale was recorded. Inherited from the recording user
-- (or chosen by tenant-wide admins). NULL = sold by a tenant-wide admin
-- with no branch context (rare but legal).
ALTER TABLE sales ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_sales_branch REFERENCES branches(id) ON DELETE SET NULL;

-- Frozen human summary of everything in this sale (e.g. "Water ×2, Installation").
-- Powers list search + the list/debt/wallet labels WITHOUT joining sale_items.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS items_summary TEXT NOT NULL;

-- NULL = walk-in / anonymous sale. Customer can be removed without orphaning it.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS customer_id UUID
    CONSTRAINT fk_sales_customer REFERENCES customers(id) ON DELETE SET NULL;

ALTER TABLE sales ADD COLUMN IF NOT EXISTS recorded_by_user_id UUID
    CONSTRAINT fk_sales_recorded_by REFERENCES users(id) ON DELETE SET NULL;

-- Sum of every sale_items line's (unit_amount * quantity), in currency_id.
-- App-written at sale time (a generated column cannot sum a child table).
-- Snapshot — never recomputed.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS total_amount NUMERIC(20,8) NOT NULL
    CHECK (total_amount > 0);

-- Currency the amounts above are stored in. NULL = USD.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_sales_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- Exchange rate (units of currency_id per 1 USD) frozen at recording time.
-- USD sales (currency_id IS NULL) always store 1. Mirrors charges.rate_per_usd_snapshot.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS rate_per_usd_snapshot NUMERIC(20,8) NOT NULL
    CHECK (rate_per_usd_snapshot > 0);

ALTER TABLE sales ADD COLUMN IF NOT EXISTS sold_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE sales ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE sales ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Soft-void fields. Set together or not at all. Reason required when set.
ALTER TABLE sales ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE sales ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_sales_voided_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE sales ADD COLUMN IF NOT EXISTS void_reason TEXT;
ALTER TABLE sales ADD COLUMN IF NOT EXISTS notes TEXT;

-- No table-level constraints: the money that used to need them (amount_paid,
-- custody) now lives on charges + collections.

CREATE INDEX IF NOT EXISTS idx_sales_tenant_sold_at
    ON sales (tenant_id, sold_at DESC);

CREATE INDEX IF NOT EXISTS idx_sales_customer
    ON sales (customer_id)
    WHERE customer_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_sales_branch
    ON sales (branch_id);

-- The human receipt number staff read off a sale card, as a PostgREST computed
-- field so the app can SEARCH on it. It STORES NOTHING: the number is just the
-- tail of the id, and the app derives it the same way (core/utils/receiptId.ts —
-- keep the length in step). A computed field is needed because Postgres has no
-- ILIKE for uuid and PostgREST refuses to cast on the left side of a filter, so
-- neither id.ilike nor id::text.ilike can ever work. The UNNAMED argument is what
-- keeps it out of /rpc — it is a virtual column, not a callable function.
CREATE OR REPLACE FUNCTION receipt_id(sales)
RETURNS TEXT LANGUAGE SQL IMMUTABLE AS $$
    SELECT UPPER(RIGHT($1.id::text, 6));
$$;

GRANT EXECUTE ON FUNCTION public.receipt_id(sales) TO authenticated;

-- ============================================================
-- SALE ITEMS (lines)
-- One row per thing sold within a sale — a PRODUCT (goods, moves stock) or a
-- SERVICE (labour, moves nothing). A sale (header) has one or more of these, in
-- any mix — products only, services only, or both.
-- item_name_snapshot + unit_amount are frozen at sale time (survive product /
-- service renames and soft-deletes). unit_amount is in the parent sale's
-- currency — every line shares one currency. line total = unit_amount * quantity
-- is derived in the app (no stored column). No branch_id: branch is inherited
-- via the parent sale (RLS EXISTS), exactly like collection_items inherit via
-- the parent collection.
-- ============================================================

CREATE TABLE IF NOT EXISTS sale_items ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();

-- Deleting the parent sale removes its lines.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS sale_id UUID NOT NULL
    CONSTRAINT fk_sale_items_sale REFERENCES sales(id) ON DELETE CASCADE;

ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_sale_items_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- What this line sells. Defaulted so every pre-services row reads correctly.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS line_type TEXT NOT NULL DEFAULT 'product'
    CONSTRAINT chk_sale_items_line_type CHECK (line_type IN ('product', 'service'));

-- Products referenced by a sale line cannot be hard-deleted. Use active = false.
-- NULL on a service line — see chk_sale_items_line_ref below.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS product_id UUID
    CONSTRAINT fk_sale_items_product REFERENCES products(id) ON DELETE RESTRICT;

-- Only ever NOT NULL before services existed, so this loosens the live column.
-- Idempotent: DROP NOT NULL on an already-nullable column is a no-op.
ALTER TABLE sale_items ALTER COLUMN product_id DROP NOT NULL;

-- Set only on a service line, and only when it came from the catalog. NULL on a
-- ONE-OFF typed service, whose name in item_name_snapshot is the whole record of
-- what was sold. Like products, a referenced service cannot be hard-deleted.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS service_id UUID
    CONSTRAINT fk_sale_items_service REFERENCES services(id) ON DELETE RESTRICT;

-- Snapshot of the product's or service's name at sale time — for a one-off
-- service it is the name itself, typed on the form.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS item_name_snapshot TEXT NOT NULL;

ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS quantity INTEGER NOT NULL DEFAULT 1
    CHECK (quantity > 0);

-- Per-unit price at sale time, in the parent sale's currency. May differ
-- from product.price (discount, rounding, currency conversion). Snapshot.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS unit_amount NUMERIC(20,8) NOT NULL
    CHECK (unit_amount > 0);

-- A line dropped by an EDIT is soft-voided, never deleted: the offline sync has
-- no tombstones for sale_items, so a deleted row would live on forever in every
-- other device's mirror. Readers filter it out in the mapper.
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;

ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE sale_items ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_sale_items_sale
    ON sale_items (sale_id);

CREATE INDEX IF NOT EXISTS idx_sale_items_tenant
    ON sale_items (tenant_id);

-- Drives the product reference count (soft-vs-hard delete of a product).
CREATE INDEX IF NOT EXISTS idx_sale_items_product
    ON sale_items (product_id);

-- Same job for services.
CREATE INDEX IF NOT EXISTS idx_sale_items_service
    ON sale_items (service_id);

-- ---- Table-level constraints ----------------------------------------------
-- Multi-column, so it cannot ride on a column's ALTER line. NOTE: this block is
-- guarded, so EDITING the rule is not picked up on a live DB — rename it or drop
-- the old constraint by hand.

DO $$
BEGIN
    -- A line points at exactly the one thing its type says it sells. A service
    -- line may still have a NULL service_id: that is the one-off typed service,
    -- whose name in item_name_snapshot is the whole record.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_sale_items_line_ref'
    ) THEN
        ALTER TABLE sale_items ADD CONSTRAINT chk_sale_items_line_ref CHECK (
            (line_type = 'product' AND product_id IS NOT NULL AND service_id IS NULL)
            OR (line_type = 'service' AND product_id IS NULL)
        );
    END IF;
END $$;

CREATE OR REPLACE TRIGGER trg_sale_items_updated_at
    BEFORE UPDATE ON sale_items
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- ============================================================
-- STOCK MOVEMENTS
-- Append-only ledger of every change to a product's stock. Stock on hand is
-- DERIVED at runtime as SUM(quantity_delta) per product — never stored as a
-- counter, same principle as debts and the collector wallet. Additive rows also
-- merge cleanly offline: two devices each selling one unit produce two rows
-- instead of clobbering one another's counter.
-- No branch_id: branch is inherited via the parent product (RLS EXISTS),
-- exactly like sale_items inherit via the parent sale.
-- ============================================================

CREATE TABLE IF NOT EXISTS stock_movements ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_stock_movements_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- A hard-deleted product (one with no sales) takes its ledger with it.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS product_id UUID NOT NULL
    CONSTRAINT fk_stock_movements_product REFERENCES products(id) ON DELETE CASCADE;

-- Signed, never zero: positive adds stock (restock), negative removes it (sale).
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS quantity_delta INTEGER NOT NULL
    CHECK (quantity_delta <> 0);

ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS reason TEXT NOT NULL
    CONSTRAINT chk_stock_movements_reason
    CHECK (reason IN ('initial', 'restock', 'adjustment', 'sale'));

-- Set only for reason = 'sale', so a movement traces back to its sale.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS sale_id UUID
    CONSTRAINT fk_stock_movements_sale REFERENCES sales(id) ON DELETE CASCADE;

-- What one unit cost to BUY ('initial' / 'restock', and a NEGATIVE 'adjustment'
-- that hands the money back — a wrong entry or stock returned to the supplier).
-- This is the only money on the ledger, and it is what makes a stock purchase an
-- expense: the Expenses view derives one row per costed non-sale movement
-- (amount = quantity_delta * unit_cost, so a negative row is a credit and is the
-- only way a stock expense comes back down). NULL = no cost recorded, so the
-- movement contributes nothing — true for every legacy row, every 'sale', and a
-- removal for damage or loss (the money was spent; only the goods are gone).
-- The three columns are always written together.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS unit_cost NUMERIC(20,8)
    CHECK (unit_cost IS NULL OR unit_cost >= 0);

-- Currency unit_cost is stored in. NULL = USD.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_stock_movements_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- Rate frozen when the stock was bought, same drift-free principle as
-- charges/collections.rate_per_usd_snapshot. 1 for USD.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS rate_per_usd_snapshot NUMERIC(20,8)
    CHECK (rate_per_usd_snapshot IS NULL OR rate_per_usd_snapshot > 0);

ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS note TEXT;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS recorded_by_user_id UUID
    CONSTRAINT fk_stock_movements_recorded_by REFERENCES users(id) ON DELETE SET NULL;

ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Soft-void, like every other ledger. Voiding a sale VOIDS its movements
-- rather than inserting opposite ones: one statement, and replaying it is
-- harmless, so a double void can never give the stock back twice.
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE stock_movements ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_stock_movements_voided_by REFERENCES users(id) ON DELETE SET NULL;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'stock_movements'::regclass AND conname = 'chk_stock_movements_sale_link'
    ) THEN
        ALTER TABLE stock_movements ADD CONSTRAINT chk_stock_movements_sale_link
            CHECK (
                (reason =  'sale' AND sale_id IS NOT NULL AND quantity_delta < 0)
                OR
                (reason <> 'sale' AND sale_id IS NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'stock_movements'::regclass
          AND conname = 'chk_stock_movements_void_consistency'
    ) THEN
        ALTER TABLE stock_movements ADD CONSTRAINT chk_stock_movements_void_consistency
            CHECK (
                (voided_at IS NULL AND voided_by IS NULL)
                OR
                (voided_at IS NOT NULL AND voided_by IS NOT NULL)
            );
    END IF;
END $$;

-- Deliberately NO check that the running total stays >= 0. Selling more than
-- you hold is blocked in the app, but the DB must accept whatever an offline
-- device replays — a rejected push would retry forever and, because the sync
-- upserts a table's dirty rows as one batch, would block every other movement.

CREATE INDEX IF NOT EXISTS idx_stock_movements_product
    ON stock_movements (product_id) WHERE voided_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_stock_movements_tenant
    ON stock_movements (tenant_id);

CREATE INDEX IF NOT EXISTS idx_stock_movements_sale
    ON stock_movements (sale_id) WHERE sale_id IS NOT NULL;

-- The Expenses view: costed, live, non-sale rows in a date range. Both signs —
-- a negative one is a credit (wrong entry / stock returned), which is the only
-- way to bring a stock expense back down. Renamed from idx_stock_movements_cost
-- because CREATE INDEX IF NOT EXISTS never updates an existing predicate.
CREATE INDEX IF NOT EXISTS idx_stock_movements_cost_live
    ON stock_movements (occurred_at)
    WHERE unit_cost IS NOT NULL AND reason <> 'sale' AND voided_at IS NULL;

CREATE OR REPLACE TRIGGER trg_stock_movements_updated_at
    BEFORE UPDATE ON stock_movements
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- Stock on hand per product. security_invoker keeps the caller's RLS on
-- stock_movements in force, so the view is tenant/branch safe by construction.
-- Requires PostgreSQL 15+ — on older servers the view would silently run as its
-- owner and leak every tenant's stock.
CREATE OR REPLACE VIEW product_stock WITH (security_invoker = true) AS
    SELECT product_id, tenant_id, SUM(quantity_delta)::INT AS on_hand
    FROM stock_movements
    WHERE voided_at IS NULL
    GROUP BY product_id, tenant_id;

GRANT SELECT ON product_stock TO authenticated;

-- ============================================================
-- CHARGES  (what a customer OWES — the bill)
-- One row per thing owed:
--   kind='month'  a subscription month for ONE service line. Created LAZILY —
--                 only when money first touches the month (or an admin bills
--                 it). An untouched unpaid month has NO row; it is computed by
--                 PaymentService.buildMonthGrid, exactly as before.
--   kind='sale'   the money side of a sales row. The sale document keeps what
--                 was sold; the charge owns what is owed.
--   kind='manual' a hand-typed debt (installation fee, penalty…).
-- amount is a SNAPSHOT, frozen with its currency + rate. What has been paid is
-- NEVER a column here — it is SUM(collection_items) (see the charge_balances
-- view). Two devices can therefore both collect offline without clobbering.
-- Two ways a charge stops being owed, and they mean different things:
--   voided_at      the bill was a MISTAKE — it never existed.
--   written_off_at the bill is REAL but will never be paid — a recorded LOSS.
-- Branch: inherited from the customer (like payments used to). branch_id is its
-- own column used ONLY for a customer-less walk-in sale charge, which has no
-- customer to inherit from.
-- ============================================================

CREATE TABLE IF NOT EXISTS charges ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE charges ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE charges ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_charges_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Only consulted when customer_id IS NULL (walk-in sale). Otherwise the branch
-- is the customer's, so a customer moving branch takes their debts with them.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_charges_branch REFERENCES branches(id) ON DELETE SET NULL;

-- NULL only for a walk-in sale charge. A month or manual charge always has one.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS customer_id UUID
    CONSTRAINT fk_charges_customer REFERENCES customers(id) ON DELETE CASCADE;

-- 'month' | 'sale' | 'manual'. Free text in the DB — the app owns the code list,
-- so a new kind needs no migration. chk_charges_kind_ref2 below keeps the
-- kind-specific columns honest.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS kind TEXT NOT NULL;

-- ---- kind = 'month' -------------------------------------------------------
-- The service line this month belongs to. Uniqueness is per line + month, so a
-- customer with several lines gets one charge per line for the same month.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS customer_plan_id UUID
    CONSTRAINT fk_charges_customer_plan REFERENCES customer_plans(id) ON DELETE CASCADE;

-- Always the first day of the month (YYYY-MM-01).
ALTER TABLE charges ADD COLUMN IF NOT EXISTS billing_month DATE
    CONSTRAINT chk_charges_billing_month_first_day
    CHECK (billing_month IS NULL OR EXTRACT(DAY FROM billing_month) = 1);

-- Consecutive months this ONE bill covers (1 = single, 3 = a quarter bundle).
-- billing_month is the FIRST month of the block. A multi-month payment stays a
-- single charge so the coverage map / "Included" cells are unchanged.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS duration_months INTEGER NOT NULL DEFAULT 1
    CHECK (duration_months >= 1);

-- Snapshot of which plan/price applied when the bill was raised. NULL = custom.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS plan_id UUID
    CONSTRAINT fk_charges_plan REFERENCES plans(id) ON DELETE SET NULL;

-- ---- kind = 'sale' --------------------------------------------------------
ALTER TABLE charges ADD COLUMN IF NOT EXISTS sale_id UUID
    CONSTRAINT fk_charges_sale REFERENCES sales(id) ON DELETE CASCADE;

-- ---- kind = 'manual' ------------------------------------------------------
ALTER TABLE charges ADD COLUMN IF NOT EXISTS description TEXT;

-- ---- Money ----------------------------------------------------------------
-- What is owed, in currency_id (NULL = USD). Frozen — never recomputed from a
-- plan or a product price.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS amount NUMERIC(20,8) NOT NULL
    CHECK (amount > 0);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_charges_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- Units of currency_id per 1 USD, frozen when the bill was raised. USD = 1.
-- This is what converts the OUTSTANDING balance to USD (what he was billed);
-- collections carry their own rate for what was actually collected.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS rate_per_usd_snapshot NUMERIC(20,8) NOT NULL
    CHECK (rate_per_usd_snapshot > 0);

-- ---- Dates ----------------------------------------------------------------
-- When the bill was raised (may be long after due_date — a January month billed
-- in March when the collector finally came).
ALTER TABLE charges ADD COLUMN IF NOT EXISTS issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- When it must be paid. THE sort key for the oldest-first waterfall and the
-- only source of ageing. month → the billing day; sale → sold_at, or later for
-- a pay-later sale; manual → picked by staff.
ALTER TABLE charges ADD COLUMN IF NOT EXISTS due_date DATE NOT NULL DEFAULT CURRENT_DATE;

ALTER TABLE charges ADD COLUMN IF NOT EXISTS recorded_by_user_id UUID
    CONSTRAINT fk_charges_recorded_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS notes TEXT;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE charges ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ---- Void: the bill was a mistake, it never existed ------------------------
ALTER TABLE charges ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_charges_voided_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS void_reason TEXT;

-- ---- Write-off: the bill is real but will never be paid (a LOSS) -----------
ALTER TABLE charges ADD COLUMN IF NOT EXISTS written_off_at TIMESTAMPTZ;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS written_off_by UUID
    CONSTRAINT fk_charges_written_off_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE charges ADD COLUMN IF NOT EXISTS write_off_reason TEXT;

-- A usage bill's parts as worked out when it was saved; amount may differ (edited).
ALTER TABLE charges ADD COLUMN IF NOT EXISTS usage_previous_reading NUMERIC(20,4);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS usage_reading NUMERIC(20,4);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS usage_units NUMERIC(20,4);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS unit_price NUMERIC(20,8);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS fixed_fee NUMERIC(20,8);
ALTER TABLE charges ADD COLUMN IF NOT EXISTS computed_amount NUMERIC(20,8);

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- Each kind fills its own columns and no other's. Same shape as
    -- chk_sale_items_line_ref. A 'sale' charge may have no customer (walk-in).
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'chk_charges_kind_ref'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT chk_charges_kind_ref
            CHECK (
                (kind = 'month'
                    AND customer_id IS NOT NULL
                    AND customer_plan_id IS NOT NULL AND billing_month IS NOT NULL
                    AND sale_id IS NULL)
                OR
                (kind = 'sale'
                    AND sale_id IS NOT NULL
                    AND customer_plan_id IS NULL AND billing_month IS NULL)
                OR
                (kind = 'manual'
                    AND customer_id IS NOT NULL
                    AND customer_plan_id IS NULL AND billing_month IS NULL
                    AND sale_id IS NULL)
            );
    END IF;

    -- voided_at and voided_by must be set together
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'chk_charges_void_consistency'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT chk_charges_void_consistency
            CHECK (
                (voided_at IS NULL AND voided_by IS NULL)
                OR
                (voided_at IS NOT NULL AND voided_by IS NOT NULL)
            );
    END IF;

    -- written_off_at and written_off_by must be set together
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'chk_charges_write_off_consistency'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT chk_charges_write_off_consistency
            CHECK (
                (written_off_at IS NULL AND written_off_by IS NULL)
                OR
                (written_off_at IS NOT NULL AND written_off_by IS NOT NULL)
            );
    END IF;

    -- A mistake and a loss are mutually exclusive statements about one bill.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'chk_charges_void_xor_write_off'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT chk_charges_void_xor_write_off
            CHECK (voided_at IS NULL OR written_off_at IS NULL);
    END IF;

    -- One bill per service line per month. The natural key the offline mirror
    -- hashes into a deterministic id, so two devices collecting the same month
    -- converge on ONE row instead of colliding here (gotcha #1).
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'uq_charges_line_month'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT uq_charges_line_month
            UNIQUE (customer_plan_id, billing_month);
    END IF;

    -- One bill per sale.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'charges'::regclass AND conname = 'uq_charges_sale'
    ) THEN
        ALTER TABLE charges ADD CONSTRAINT uq_charges_sale UNIQUE (sale_id);
    END IF;
END $$;

-- NOTE: there is deliberately NO check that SUM(collection_items) <= amount.
-- The server must accept whatever an offline device replays — the same reason
-- stock_movements has no on_hand >= 0 check. Overpay is refused in the service.

CREATE INDEX IF NOT EXISTS idx_charges_tenant_id
    ON charges (tenant_id);

CREATE INDEX IF NOT EXISTS idx_charges_customer_id
    ON charges (customer_id);

CREATE INDEX IF NOT EXISTS idx_charges_customer_plan_id
    ON charges (customer_plan_id);

-- The debts list and the waterfall both walk a tenant's bills by due date.
CREATE INDEX IF NOT EXISTS idx_charges_tenant_due_date
    ON charges (tenant_id, due_date);

CREATE INDEX IF NOT EXISTS idx_charges_sale_id
    ON charges (sale_id)
    WHERE sale_id IS NOT NULL;

-- ============================================================
-- COLLECTIONS  (money physically handed over — the header)
-- One row = ONE hand-over of cash: "$55, 20 Mar, taken by Sami". Where it went
-- is the collection_items child table — one hand-over can settle several bills
-- (the oldest-first waterfall), and one bill can receive several hand-overs
-- (installments). That many-to-many is the whole reason this table exists
-- separately from charges.
-- ONE CURRENCY PER COLLECTION, and it must equal the currency of every charge
-- it pays — which is why collection_items carries no currency of its own. A
-- customer owing in two currencies is collected from twice.
-- This is now the ONLY table in the schema carrying wallet custody.
-- ============================================================

CREATE TABLE IF NOT EXISTS collections ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE collections ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE collections ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_collections_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Only consulted when customer_id IS NULL (walk-in sale), like charges.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_collections_branch REFERENCES branches(id) ON DELETE SET NULL;

-- NULL only for a walk-in sale's cash.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS customer_id UUID
    CONSTRAINT fk_collections_customer REFERENCES customers(id) ON DELETE CASCADE;

-- The physical cash handed over, in currency_id (NULL = USD). Equals the sum of
-- its items — enforced in the service, not here, because an offline replay must
-- always be accepted.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS amount NUMERIC(20,8) NOT NULL
    CHECK (amount > 0);
ALTER TABLE collections ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_collections_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- Units of currency_id per 1 USD, frozen when the money arrived. USD = 1.
-- THIS is the rate every revenue and wallet figure uses (cash basis).
ALTER TABLE collections ADD COLUMN IF NOT EXISTS rate_per_usd_snapshot NUMERIC(20,8) NOT NULL
    CHECK (rate_per_usd_snapshot > 0);

-- When the money arrived. The revenue date — never a billing month.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS received_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE collections ADD COLUMN IF NOT EXISTS received_by_user_id UUID
    CONSTRAINT fk_collections_received_by REFERENCES users(id) ON DELETE SET NULL;

ALTER TABLE collections ADD COLUMN IF NOT EXISTS notes TEXT;

-- What the cash PAID FOR: the one kind all its items share, or 'mixed'. Frozen by
-- the app at collect time (like sales.items_summary) because a collection's items
-- never change afterwards -- it is what makes the history's type filter one
-- indexed predicate instead of a COUNT(DISTINCT) no PostgREST query can express.
-- Free text: the app owns the code list, so a new kind needs no migration.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS kind TEXT;

ALTER TABLE collections ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE collections ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Soft void. Voiding the header un-applies every one of its items at once, so
-- all the balances it touched come back — one action, one reason, one audit row.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE collections ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_collections_voided_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE collections ADD COLUMN IF NOT EXISTS void_reason TEXT;

-- Collector wallet: who physically holds this cash RIGHT NOW. Starts as the
-- receiving user and moves up the chain on each handover (collector → branch
-- admin → tenant-wide admin). NULL = in nobody's wallet.
ALTER TABLE collections ADD COLUMN IF NOT EXISTS held_by_user_id UUID
    CONSTRAINT fk_collections_held_by REFERENCES users(id) ON DELETE SET NULL;

-- Final settlement: when the cash left the wallet chain and who took it out.
-- Set together, and only alongside held_by_user_id = NULL (chk_collections_custody).
ALTER TABLE collections ADD COLUMN IF NOT EXISTS remitted_at TIMESTAMPTZ;
ALTER TABLE collections ADD COLUMN IF NOT EXISTS remitted_by UUID
    CONSTRAINT fk_collections_remitted_by REFERENCES users(id) ON DELETE SET NULL;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'collections'::regclass AND conname = 'chk_collections_void_consistency'
    ) THEN
        ALTER TABLE collections ADD CONSTRAINT chk_collections_void_consistency
            CHECK (
                (voided_at IS NULL AND voided_by IS NULL)
                OR
                (voided_at IS NOT NULL AND voided_by IS NOT NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'collections'::regclass AND conname = 'chk_collections_remitted_consistency'
    ) THEN
        ALTER TABLE collections ADD CONSTRAINT chk_collections_remitted_consistency
            CHECK (
                (remitted_at IS NULL AND remitted_by IS NULL)
                OR
                (remitted_at IS NOT NULL AND remitted_by IS NOT NULL)
            );
    END IF;

    -- Settled cash is in nobody's wallet
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'collections'::regclass AND conname = 'chk_collections_custody'
    ) THEN
        ALTER TABLE collections ADD CONSTRAINT chk_collections_custody
            CHECK (remitted_at IS NULL OR held_by_user_id IS NULL);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_collections_tenant_received_at
    ON collections (tenant_id, received_at DESC);

CREATE INDEX IF NOT EXISTS idx_collections_customer_id
    ON collections (customer_id);

-- Collector wallet: the cash a user is holding (not settled, not voided).
CREATE INDEX IF NOT EXISTS idx_collections_holder
    ON collections (held_by_user_id)
    WHERE held_by_user_id IS NOT NULL AND voided_at IS NULL;

-- The money-in history's type filter.
CREATE INDEX IF NOT EXISTS idx_collections_kind
    ON collections (tenant_id, kind);

-- ============================================================
-- COLLECTION ITEMS  (which bill the money paid — the lines)
-- One row per charge a collection settles. amount is in the PARENT
-- COLLECTION's currency, which the service guarantees equals the charge's — so
-- this table needs no currency or rate of its own and a balance always closes
-- at exactly zero (no rate drift, no leftover 3 LBP).
-- No branch_id: inherited via the parent collection (RLS EXISTS), exactly like
-- sale_items inherit via the parent sale.
-- Never soft-voided on its own — voiding the parent collection un-applies the
-- whole hand-over, which is the only truthful unit to undo.
-- ============================================================

CREATE TABLE IF NOT EXISTS collection_items ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_collection_items_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS collection_id UUID NOT NULL
    CONSTRAINT fk_collection_items_collection REFERENCES collections(id) ON DELETE CASCADE;
ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS charge_id UUID NOT NULL
    CONSTRAINT fk_collection_items_charge REFERENCES charges(id) ON DELETE CASCADE;

ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS amount NUMERIC(20,8) NOT NULL
    CHECK (amount > 0);

ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE collection_items ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- A collection pays a given bill at most once — an edit updates the line.
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'collection_items'::regclass AND conname = 'uq_collection_items_pair'
    ) THEN
        ALTER TABLE collection_items ADD CONSTRAINT uq_collection_items_pair
            UNIQUE (collection_id, charge_id);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_collection_items_charge_id
    ON collection_items (charge_id);

CREATE INDEX IF NOT EXISTS idx_collection_items_collection_id
    ON collection_items (collection_id);

-- ============================================================
-- CHARGE BALANCES (view)
-- What is still owed on every live bill. Balance is NEVER a stored column —
-- same rule as product_stock: an offline device must be able to add money
-- without clobbering a counter. Voiding a collection makes its items vanish
-- from here and the balance comes back on its own, with nothing to recompute.
-- Excludes VOIDED bills only. A written-off bill stays here on purpose: a
-- write-off gives up on the REMAINDER, it does not un-collect what was already
-- handed over, and hiding the row made real money read as 0 (gotcha #115).
-- "No longer owed" is decided by ChargeRepository.find(), not by this view.
-- `down_paid` is the ONE column here that is not a plain charges column: it is
-- what the bill took on the day it was raised, so "did this leave the customer
-- owing?" is `down_paid < amount` — the question the debt history is built on.
-- ============================================================

-- The CASE is load-bearing: `p.voided_at IS NULL` sits in the LEFT JOIN's ON
-- clause, so a voided collection does not remove its items from the result — it
-- only leaves `p` all-NULL. A bare SUM(i.amount) would keep counting voided
-- cash, and voiding a payment would never give the balance back.
-- The columns after `balance` carry NO new information — every one is a plain
-- `charges` column, exposed so the view can be FILTERED on the server. Without
-- them "which bills still owe?" could only be answered by downloading every bill
-- the tenant ever raised and posting its ids back in an IN list (gotcha #118).
-- They are appended, never inserted: CREATE OR REPLACE VIEW may add columns at
-- the end but may not rename, retype or reorder the ones already there.
CREATE OR REPLACE VIEW charge_balances WITH (security_invoker = true) AS
    SELECT c.id,
           c.tenant_id,
           c.amount,
           COALESCE(SUM(CASE WHEN p.id IS NULL THEN 0 ELSE i.amount END), 0) AS paid,
           c.amount
             - COALESCE(SUM(CASE WHEN p.id IS NULL THEN 0 ELSE i.amount END), 0) AS balance,
           c.branch_id,
           c.customer_id,
           c.customer_plan_id,
           c.kind,
           c.due_date,
           c.written_off_at,
           -- What was handed over WHEN THE BILL WAS RAISED: the earliest live
           -- hand-over on it, which for a sale is the down payment written in
           -- the same operation as the bill. `down_paid` is 0 (never NULL) when
           -- nothing ever arrived, so `down_paid < amount` is a total test and
           -- needs no IS NULL branch. This is what lets the debt history ask
           -- "did this bill leave the customer owing?" in the WHERE rather than
           -- by downloading every bill and inspecting its payments.
           COALESCE((
               SELECT SUM(i2.amount)
                 FROM collection_items i2
                 JOIN collections p2 ON p2.id = i2.collection_id
                WHERE i2.charge_id = c.id
                  AND p2.voided_at IS NULL
                  AND p2.received_at = (
                      SELECT MIN(p3.received_at)
                        FROM collection_items i3
                        JOIN collections p3 ON p3.id = i3.collection_id
                       WHERE i3.charge_id = c.id AND p3.voided_at IS NULL)
           ), 0) AS down_paid,
           -- The same fact as a boolean, because PostgREST can only compare a
           -- column to a LITERAL — `down_paid < amount` is unfilterable from the
           -- client, so the comparison is made here and filtered as `is.true`.
           (COALESCE((
               SELECT SUM(i2.amount)
                 FROM collection_items i2
                 JOIN collections p2 ON p2.id = i2.collection_id
                WHERE i2.charge_id = c.id
                  AND p2.voided_at IS NULL
                  AND p2.received_at = (
                      SELECT MIN(p3.received_at)
                        FROM collection_items i3
                        JOIN collections p3 ON p3.id = i3.collection_id
                       WHERE i3.charge_id = c.id AND p3.voided_at IS NULL)
           ), 0) < c.amount) AS became_debt,
           c.created_at,
           c.updated_at
    FROM charges c
    LEFT JOIN collection_items i ON i.charge_id = c.id
    LEFT JOIN collections p ON p.id = i.collection_id AND p.voided_at IS NULL
    WHERE c.voided_at IS NULL
    GROUP BY c.id;

GRANT SELECT ON charge_balances TO authenticated;


-- ============================================================
-- EXPENSES
-- Money the business SPENT — the counterweight to the three cash-in ledgers
-- (the collections ledger), so the dashboard can show a real net.
-- Only HAND-TYPED expenses are stored here (rent, salaries, fuel…). The cost of
-- buying stock is NOT a row in this table: it is DERIVED at runtime from
-- stock_movements.unit_cost, so correcting stock corrects the expense too — a
-- costed negative movement is how an over-stated stock expense comes back down.
-- Owns its branch_id (NULL = a company-wide expense), unlike debts which
-- inherit via the customer. ADMIN-ONLY (RLS) — salaries and rent are not staff
-- business. Soft-void only; there is no edit.
-- ============================================================

CREATE TABLE IF NOT EXISTS expenses ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE expenses ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_expenses_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- NULL = a company-wide expense (not charged to any one branch).
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_expenses_branch REFERENCES branches(id) ON DELETE SET NULL;

-- What kind of expense. Free text at the DB level (the app owns the code list
-- in expenseCategories.ts) so a new category never needs a migration.
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'other';

-- What the money went on. Shown as the row label.
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS description TEXT;

ALTER TABLE expenses ADD COLUMN IF NOT EXISTS amount NUMERIC(20,8) NOT NULL
    CHECK (amount > 0);

-- Currency the amount is stored in. NULL = USD.
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_expenses_currency REFERENCES currencies(id) ON DELETE RESTRICT;

-- Rate frozen at recording time (units per 1 USD; 1 for USD).
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS rate_per_usd_snapshot NUMERIC(20,8) NOT NULL
    CHECK (rate_per_usd_snapshot > 0);

ALTER TABLE expenses ADD COLUMN IF NOT EXISTS recorded_by_user_id UUID
    CONSTRAINT fk_expenses_recorded_by REFERENCES users(id) ON DELETE SET NULL;

-- When the money actually went out — user-picked, and what every month bucket
-- keys off. NOT created_at: last month's rent can be entered today.
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS incurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Soft-void fields. Set together or not at all.
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_expenses_voided_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS void_reason TEXT;
ALTER TABLE expenses ADD COLUMN IF NOT EXISTS notes TEXT;

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'expenses'::regclass AND conname = 'chk_expenses_void_consistency'
    ) THEN
        ALTER TABLE expenses ADD CONSTRAINT chk_expenses_void_consistency
            CHECK (
                (voided_at IS NULL AND voided_by IS NULL)
                OR
                (voided_at IS NOT NULL AND voided_by IS NOT NULL)
            );
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_expenses_tenant_incurred
    ON expenses (tenant_id, incurred_at);

CREATE INDEX IF NOT EXISTS idx_expenses_branch_id
    ON expenses (branch_id);

-- ============================================================
-- SKIPPED MONTHS
-- A month a service line is NOT expected to pay (vacation, free month, …).
-- One row per (service line, month) — the same grain as a month charge — and the
-- state is a BOOLEAN toggle: skip = true, unskip = false. The row is kept
-- either way so `updated_at` carries the change to other devices (offline
-- sync is latest-updated_at-wins; a deleted row would carry nothing).
-- Carries NO money: skipping never creates or clears a debt.
-- No branch_id: inherited via the customer, exactly like charges.
-- ============================================================

CREATE TABLE IF NOT EXISTS skipped_months ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_skipped_months_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS customer_id UUID NOT NULL
    CONSTRAINT fk_skipped_months_customer REFERENCES customers(id) ON DELETE CASCADE;

-- The service line this month belongs to.
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS customer_plan_id UUID NOT NULL
    CONSTRAINT fk_skipped_months_customer_plan REFERENCES customer_plans(id) ON DELETE CASCADE;

ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS billing_month DATE NOT NULL
    CONSTRAINT chk_skipped_months_billing_month_first_day
    CHECK (EXTRACT(DAY FROM billing_month) = 1);

-- false = the skip was removed (the row stays as history).
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS skipped BOOLEAN NOT NULL DEFAULT TRUE;

-- Optional reason shown on the month cell / skip sheet.
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS note TEXT;

ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS skipped_by_user_id UUID
    CONSTRAINT fk_skipped_months_skipped_by REFERENCES users(id) ON DELETE SET NULL;

ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE skipped_months ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    -- One skip state per service line per month (mirrors the charges natural key,
    -- and lets offline derive a deterministic id so two devices converge).
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'skipped_months'::regclass AND conname = 'uq_skipped_months_line_month'
    ) THEN
        ALTER TABLE skipped_months ADD CONSTRAINT uq_skipped_months_line_month
            UNIQUE (customer_plan_id, billing_month);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_skipped_months_tenant_id
    ON skipped_months (tenant_id);

CREATE INDEX IF NOT EXISTS idx_skipped_months_customer_id
    ON skipped_months (customer_id);

CREATE INDEX IF NOT EXISTS idx_skipped_months_active_month
    ON skipped_months (billing_month)
    WHERE skipped;

-- ============================================================
-- USAGE READINGS
-- One meter reading (or typed usage) per usage service line per month — the
-- same grain and natural key as a month charge, so two offline devices
-- converge on ONE row. Carries NO money: the bill is worked out from this row
-- and the month's price (plan_price_changes) until money or an edit saves it.
-- old_meter_final / new_meter_start are set only in the month a meter was replaced.
-- ============================================================

CREATE TABLE IF NOT EXISTS usage_readings ();

ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_usage_readings_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS customer_id UUID NOT NULL
    CONSTRAINT fk_usage_readings_customer REFERENCES customers(id) ON DELETE CASCADE;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS customer_plan_id UUID NOT NULL
    CONSTRAINT fk_usage_readings_customer_plan REFERENCES customer_plans(id) ON DELETE CASCADE;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS billing_month DATE NOT NULL
    CONSTRAINT chk_usage_readings_billing_month_first_day
    CHECK (EXTRACT(DAY FROM billing_month) = 1);
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS reading NUMERIC(20,4)
    CONSTRAINT chk_usage_readings_reading CHECK (reading IS NULL OR reading >= 0);
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS units NUMERIC(20,4)
    CONSTRAINT chk_usage_readings_units CHECK (units IS NULL OR units >= 0);
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS old_meter_final NUMERIC(20,4)
    CONSTRAINT chk_usage_readings_old_meter_final CHECK (old_meter_final IS NULL OR old_meter_final >= 0);
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS new_meter_start NUMERIC(20,4)
    CONSTRAINT chk_usage_readings_new_meter_start CHECK (new_meter_start IS NULL OR new_meter_start >= 0);
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS new_meter_number TEXT;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS recorded_by_user_id UUID
    CONSTRAINT fk_usage_readings_recorded_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS voided_by UUID
    CONSTRAINT fk_usage_readings_voided_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE usage_readings ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ---- Table-level constraints (multi-column — cannot ride on an ADD COLUMN) --

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'usage_readings'::regclass AND conname = 'uq_usage_readings_line_month'
    ) THEN
        ALTER TABLE usage_readings ADD CONSTRAINT uq_usage_readings_line_month
            UNIQUE (customer_plan_id, billing_month);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'usage_readings'::regclass AND conname = 'chk_usage_readings_value'
    ) THEN
        ALTER TABLE usage_readings ADD CONSTRAINT chk_usage_readings_value
            CHECK (reading IS NOT NULL OR units IS NOT NULL);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'usage_readings'::regclass AND conname = 'chk_usage_readings_meter_change'
    ) THEN
        ALTER TABLE usage_readings ADD CONSTRAINT chk_usage_readings_meter_change
            CHECK (
                (old_meter_final IS NULL AND new_meter_start IS NULL)
                OR
                (old_meter_final IS NOT NULL AND new_meter_start IS NOT NULL AND reading IS NOT NULL)
            );
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_usage_readings_tenant_id
    ON usage_readings (tenant_id);

CREATE INDEX IF NOT EXISTS idx_usage_readings_customer_id
    ON usage_readings (customer_id);

CREATE INDEX IF NOT EXISTS idx_usage_readings_billing_month
    ON usage_readings (billing_month)
    WHERE voided_at IS NULL;

-- ============================================================
-- PRICE CHANGES — append-only month prices, see gotcha #185
-- ============================================================

CREATE TABLE IF NOT EXISTS plan_price_changes ();

ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_plan_price_changes_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS plan_id UUID NOT NULL
    CONSTRAINT fk_plan_price_changes_plan REFERENCES plans(id) ON DELETE CASCADE;
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS from_month DATE
    CONSTRAINT chk_plan_price_changes_from_month_first_day
    CHECK (from_month IS NULL OR EXTRACT(DAY FROM from_month) = 1);
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS price NUMERIC(20,8)
    CHECK (price IS NULL OR price > 0);
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS currency_id UUID
    CONSTRAINT fk_plan_price_changes_currency REFERENCES currencies(id) ON DELETE RESTRICT;
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS duration_months INTEGER NOT NULL DEFAULT 1
    CHECK (duration_months >= 1);
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS is_custom_price BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
-- Usage plans only: this row prices exactly from_month (price = unit price), never later months.
ALTER TABLE plan_price_changes ADD COLUMN IF NOT EXISTS fixed_fee NUMERIC(20,8)
    CONSTRAINT chk_plan_price_changes_fixed_fee CHECK (fixed_fee IS NULL OR fixed_fee >= 0);

CREATE INDEX IF NOT EXISTS idx_plan_price_changes_tenant_id
    ON plan_price_changes (tenant_id);

CREATE INDEX IF NOT EXISTS idx_plan_price_changes_plan_id
    ON plan_price_changes (plan_id);

CREATE TABLE IF NOT EXISTS line_price_changes ();

ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_line_price_changes_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS customer_id UUID NOT NULL
    CONSTRAINT fk_line_price_changes_customer REFERENCES customers(id) ON DELETE CASCADE;
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS customer_plan_id UUID NOT NULL
    CONSTRAINT fk_line_price_changes_customer_plan REFERENCES customer_plans(id) ON DELETE CASCADE;
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS from_month DATE
    CONSTRAINT chk_line_price_changes_from_month_first_day
    CHECK (from_month IS NULL OR EXTRACT(DAY FROM from_month) = 1);
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS custom_price NUMERIC(20,8)
    CHECK (custom_price IS NULL OR custom_price > 0);
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS custom_currency_id UUID
    CONSTRAINT fk_line_price_changes_currency REFERENCES currencies(id) ON DELETE RESTRICT;
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE line_price_changes ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_line_price_changes_tenant_id
    ON line_price_changes (tenant_id);

CREATE INDEX IF NOT EXISTS idx_line_price_changes_customer_id
    ON line_price_changes (customer_id);

CREATE INDEX IF NOT EXISTS idx_line_price_changes_customer_plan_id
    ON line_price_changes (customer_plan_id);

-- ============================================================
-- EXCEPTION LOGS
-- Local-first crash/error log written by the native app's global error
-- logger (React ErrorBoundary, RN ErrorUtils global handler, repository
-- catch blocks). Synced PUSH-ONLY from client to server — the server copy
-- is a centralized read sink for developers and is never pulled back down
-- into any device's local SQLite mirror (see docs/offline.md).
-- ============================================================

CREATE TABLE IF NOT EXISTS exception_logs ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();

-- Nullable: an error can occur before a tenant/user is established (e.g. login screen).
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS tenant_id UUID
    CONSTRAINT fk_exception_logs_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS user_id UUID
    CONSTRAINT fk_exception_logs_user REFERENCES users(id) ON DELETE SET NULL;

-- Snapshot so the log stays readable if the user row is later deleted.
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS username TEXT;

-- Where the error was caught: 'boundary' | 'global_handler' | 'unhandled_rejection' | 'repository' | 'service'.
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS source TEXT NOT NULL;
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS message TEXT NOT NULL;
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS stack TEXT;

-- Free-form extra info (e.g. which repository/table was involved).
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS context TEXT;

ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE exception_logs ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_exception_logs_tenant_id
    ON exception_logs (tenant_id);

CREATE INDEX IF NOT EXISTS idx_exception_logs_occurred_at
    ON exception_logs (occurred_at);

-- ============================================================
-- AUDIT LOGS
-- Append-only trail of every create / edit / delete / void the app makes:
-- who did it, when, and which fields changed from what to what.
--
-- WRITTEN BY THE APP, NEVER BY A TRIGGER. A trigger only fires when the row
-- reaches Postgres, which for an offline device is at the next sync — it would
-- record the sync moment and the syncing session instead of the real action and
-- the real person, and an offline device would hold no history at all. So the
-- client builds the row next to the change (inside the same local transaction).
--
-- The client mirror keeps a rolling 30-day window (TableSpec.pullDays); the
-- server keeps everything, and the full trail is read online on demand.
-- See docs/features.md → Audit Trail.
-- ============================================================

CREATE TABLE IF NOT EXISTS audit_logs ();

-- ---- Columns --------------------------------------------------------------

ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_audit_logs_tenant REFERENCES tenants(id) ON DELETE CASCADE;

-- Denormalized from the changed row (or its parent) so a branch-scoped admin
-- filters on one column instead of an EXISTS per audited table.
-- NULL = a tenant-wide record (currencies, settings) → every admin sees it.
-- Deliberately NO foreign key: every other table uses ON DELETE SET NULL, which
-- here would blank the trail when a branch is deleted. Evidence must outlive it.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS branch_id UUID;

ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS table_name TEXT NOT NULL;
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS record_id UUID NOT NULL;
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS action TEXT NOT NULL
    CONSTRAINT chk_audit_logs_action_v2
    CHECK (action IN ('create', 'update', 'delete', 'void', 'restore', 'import'));

-- A live database already holds the column, so the line above never re-runs
-- there; the old check is dropped in migration.sql (2026-10-20) and this adds
-- the new one in its place.
DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'audit_logs'::regclass
          AND conname = 'chk_audit_logs_action_v2'
    ) THEN
        ALTER TABLE audit_logs ADD CONSTRAINT chk_audit_logs_action_v2
            CHECK (action IN ('create', 'update', 'delete', 'void', 'restore', 'import'));
    END IF;
END $$;

-- update/void/restore: ONLY the changed columns. delete: the whole row. create: NULL.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS before_data JSONB;
-- create: the whole new row. update/void/restore: ONLY the changed columns. delete: NULL.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS after_data JSONB;
-- update/void/restore: ["amount_paid","notes"]. Otherwise NULL.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS changed JSONB;

-- Frozen one-line description, so the entry stays readable after the row is gone.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS label TEXT;
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS subject TEXT;

-- The same owner as an id — what a customer's whole timeline filters on.
-- Frozen like `subject` and never joined back, so no FK: the trail must
-- outlive the customer. NULL for a record that belongs to nobody.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS subject_id UUID;

ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS actor_user_id UUID
    CONSTRAINT fk_audit_logs_actor REFERENCES users(id) ON DELETE SET NULL;

-- Snapshot (like exception_logs.username): survives the user being deleted.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS actor_username TEXT;

-- When the STAFF acted, from the device clock. NOT the sync moment — that is
-- exactly what makes a DB trigger unusable here. Drives the 30-day window.
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE audit_logs ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_audit_logs_tenant_occurred
    ON audit_logs (tenant_id, occurred_at DESC);

-- Serves the per-record History sheet.
CREATE INDEX IF NOT EXISTS idx_audit_logs_record
    ON audit_logs (table_name, record_id, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_actor
    ON audit_logs (actor_user_id, occurred_at DESC);

-- The offline client's incremental pull cursor (WHERE updated_at > cursor).
CREATE INDEX IF NOT EXISTS idx_audit_logs_updated_at
    ON audit_logs (updated_at);

-- Serves the customer History sheet.
CREATE INDEX IF NOT EXISTS idx_audit_logs_subject
    ON audit_logs (subject_id, occurred_at DESC);

-- ============================================================
-- ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE tenants     ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_options ENABLE ROW LEVEL SECURITY;
ALTER TABLE tenant_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE currencies  ENABLE ROW LEVEL SECURITY;
ALTER TABLE branches   ENABLE ROW LEVEL SECURITY;
ALTER TABLE users      ENABLE ROW LEVEL SECURITY;
ALTER TABLE plans      ENABLE ROW LEVEL SECURITY;
ALTER TABLE customers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_plans ENABLE ROW LEVEL SECURITY;
-- No policy follows for this one: service_role only. See its table comment.
ALTER TABLE customer_portal_lockouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE products   ENABLE ROW LEVEL SECURITY;
ALTER TABLE services   ENABLE ROW LEVEL SECURITY;
ALTER TABLE sales      ENABLE ROW LEVEL SECURITY;
ALTER TABLE sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE charges    ENABLE ROW LEVEL SECURITY;
ALTER TABLE collections ENABLE ROW LEVEL SECURITY;
ALTER TABLE collection_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses   ENABLE ROW LEVEL SECURITY;
ALTER TABLE skipped_months ENABLE ROW LEVEL SECURITY;
ALTER TABLE usage_readings ENABLE ROW LEVEL SECURITY;
ALTER TABLE plan_price_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE line_price_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE exception_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- ACCEPT A CUSTOMER REQUEST
-- Marking the request and raising the allowance are two writes, and this is
-- money — a torn write mis-bills a tenant. SuperAdminWeb talks plain PostgREST
-- with no transaction, so both writes live here instead.
-- REVOKEd from every tenant role: without that, an admin could accept their
-- own request. Only service_role keeps EXECUTE.
-- ============================================================

CREATE OR REPLACE FUNCTION accept_customer_request(
    p_request_id UUID,
    p_granted INT,
    p_granted_plans INT
)
RETURNS customer_requests
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_row customer_requests;
BEGIN
    UPDATE customer_requests
    SET status = 'accepted',
        granted_count = p_granted,
        granted_plans = p_granted_plans,
        decided_at = NOW()
    WHERE id = p_request_id
      AND status = 'pending'
    RETURNING * INTO v_row;

    IF v_row.id IS NULL THEN
        RAISE EXCEPTION 'Request is not pending';
    END IF;

    -- GREATEST keeps plan_allowance >= customer_allowance without the owner
    -- having to grant service lines every time they grant customers.
    UPDATE tenants
    SET customer_allowance = customer_allowance + p_granted,
        plan_allowance = GREATEST(
            plan_allowance + COALESCE(p_granted_plans, 0),
            customer_allowance + p_granted)
    WHERE id = v_row.tenant_id;

    RETURN v_row;
END;
$$;

REVOKE EXECUTE ON FUNCTION accept_customer_request(UUID, INT, INT) FROM anon, authenticated, public;

-- ============================================================
-- HELPER FUNCTION
-- Extracts tenant_id from the Supabase JWT — NULL while the SaaS owner has
-- the tenant turned off, so every tenant policy shuts it out at once.
-- The JWT must include a custom claim: { "tenant_id": "<uuid>" }
-- Set this up in Supabase Dashboard → Auth → Hooks, or via
-- a custom access token hook that reads from public.users.
-- ============================================================

CREATE OR REPLACE FUNCTION current_tenant_id()
RETURNS UUID AS $$
    SELECT t.id
    FROM public.tenants t
    WHERE t.id = (auth.jwt() ->> 'tenant_id')::uuid
      AND t.active;
$$ LANGUAGE SQL STABLE SECURITY DEFINER;

-- ============================================================
-- HELPER FUNCTION
-- Returns the calling user's branch_id, or NULL if they are a
-- tenant-wide admin (branch_id IS NULL in public.users).
-- Used by branch-aware RLS policies.
-- ============================================================

CREATE OR REPLACE FUNCTION current_branch_id()
RETURNS UUID AS $$
    SELECT branch_id FROM public.users WHERE id = auth.uid();
$$ LANGUAGE SQL STABLE SECURITY DEFINER;

-- ============================================================
-- LOWER A TENANT'S OWN ALLOWANCES
-- Raising is owner-only (a request the owner accepts), but LOWERING only ever
-- saves the tenant money, so an admin does it themselves and it applies at
-- once. SECURITY DEFINER because trg_tenants_guard_billing and the missing
-- UPDATE policy both block a tenant-side write to either allowance.
-- BOTH limits move in ONE call, because plan_allowance >= customer_allowance
-- means two separate calls could never be ordered safely.
-- The active floors are counted HERE, never taken from the client — a forged
-- count would strand the tenant over their own cap.
-- ============================================================

CREATE OR REPLACE FUNCTION lower_allowances(
    p_customer_allowance INT,
    p_plan_allowance INT
)
RETURNS tenants
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_tenant_id UUID := current_tenant_id();
    v_current_customers INT;
    v_current_plans INT;
    v_pricing_model TEXT;
    v_active_customers INT;
    v_active_plans INT;
    v_row tenants;
BEGIN
    IF v_tenant_id IS NULL THEN
        RAISE EXCEPTION 'No tenant on this session';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.users u
        WHERE u.id = auth.uid()
          AND u.role IN ('admin', 'superadmin')
          AND u.active = true
    ) THEN
        RAISE EXCEPTION 'Only an admin may change the limits';
    END IF;

    IF p_customer_allowance IS NULL OR p_customer_allowance < 20 THEN
        RAISE EXCEPTION 'The customer limit cannot go below 20';
    END IF;

    IF p_plan_allowance IS NULL OR p_plan_allowance < p_customer_allowance THEN
        RAISE EXCEPTION 'The service-line limit cannot go below the customer limit';
    END IF;

    SELECT customer_allowance, plan_allowance, pricing_model
      INTO v_current_customers, v_current_plans, v_pricing_model
      FROM tenants WHERE id = v_tenant_id;

    IF v_pricing_model <> 'per_line' THEN
        RAISE EXCEPTION 'A package or unlimited plan is changed by support';
    END IF;

    IF p_customer_allowance > v_current_customers OR p_plan_allowance > v_current_plans THEN
        RAISE EXCEPTION 'This door only lowers the limits; request more to raise them';
    END IF;

    IF p_customer_allowance = v_current_customers AND p_plan_allowance = v_current_plans THEN
        RAISE EXCEPTION 'Nothing to lower';
    END IF;

    SELECT COUNT(*) INTO v_active_customers
    FROM customers
    WHERE tenant_id = v_tenant_id AND active = true;

    IF p_customer_allowance < v_active_customers THEN
        RAISE EXCEPTION 'active_customers_exceed_limit:%:%', v_active_customers, p_customer_allowance;
    END IF;

    -- A line on a deactivated customer is not billed, so it does not count.
    SELECT COUNT(*) INTO v_active_plans
    FROM customer_plans p
    JOIN customers c ON c.id = p.customer_id
    WHERE p.tenant_id = v_tenant_id AND p.active = true AND c.active = true;

    IF p_plan_allowance < v_active_plans THEN
        RAISE EXCEPTION 'active_plans_exceed_limit:%:%', v_active_plans, p_plan_allowance;
    END IF;

    UPDATE tenants
    SET customer_allowance = p_customer_allowance,
        plan_allowance = p_plan_allowance
    WHERE id = v_tenant_id
    RETURNING * INTO v_row;

    RETURN v_row;
END;
$$;

-- Deliberately the OPPOSITE of accept_customer_request above: tenant admins are
-- meant to call this one, and every refusal is inside the body.
GRANT EXECUTE ON FUNCTION lower_allowances(INT, INT) TO authenticated;
REVOKE EXECUTE ON FUNCTION lower_allowances(INT, INT) FROM anon;

-- ============================================================
-- UPDATE PLAN WITH PRICE HISTORY
-- Atomic update of a plan row and its price history rows.
-- ============================================================

CREATE OR REPLACE FUNCTION update_plan_with_price_history(
    p_plan_id UUID,
    p_name TEXT,
    p_price NUMERIC,
    p_is_custom_price BOOLEAN,
    p_duration_months INT,
    p_currency_id UUID,
    p_branch_id UUID,
    p_initial_id UUID,
    p_initial_price NUMERIC,
    p_initial_currency_id UUID,
    p_initial_duration_months INT,
    p_initial_is_custom_price BOOLEAN,
    p_initial_created_at TIMESTAMPTZ,
    p_change_id UUID,
    p_change_from_month DATE,
    p_change_created_at TIMESTAMPTZ
)
RETURNS plans
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
    v_tenant_id UUID := current_tenant_id();
    v_plan plans;
BEGIN
    IF v_tenant_id IS NULL THEN
        RAISE EXCEPTION 'No tenant on this session';
    END IF;

    UPDATE plans
    SET name = p_name,
        price = p_price,
        is_custom_price = p_is_custom_price,
        duration_months = p_duration_months,
        currency_id = p_currency_id,
        branch_id = p_branch_id
    WHERE id = p_plan_id
      AND tenant_id = v_tenant_id
    RETURNING * INTO v_plan;

    IF v_plan.id IS NULL THEN
        RAISE EXCEPTION 'Plan not found';
    END IF;

    IF p_initial_id IS NOT NULL THEN
        INSERT INTO plan_price_changes (
            id, tenant_id, plan_id, from_month, price, currency_id, duration_months, is_custom_price, created_at
        ) VALUES (
            p_initial_id,
            v_tenant_id,
            p_plan_id,
            NULL,
            p_initial_price,
            p_initial_currency_id,
            p_initial_duration_months,
            p_initial_is_custom_price,
            COALESCE(p_initial_created_at, NOW())
        )
        ON CONFLICT (id) DO NOTHING;
    END IF;

    INSERT INTO plan_price_changes (
        id, tenant_id, plan_id, from_month, price, currency_id, duration_months, is_custom_price, created_at
    ) VALUES (
        p_change_id,
        v_tenant_id,
        p_plan_id,
        p_change_from_month,
        p_price,
        p_currency_id,
        p_duration_months,
        p_is_custom_price,
        COALESCE(p_change_created_at, NOW())
    );

    RETURN v_plan;
END;
$$;

GRANT EXECUTE ON FUNCTION update_plan_with_price_history(
    UUID, TEXT, NUMERIC, BOOLEAN, INT, UUID, UUID,
    UUID, NUMERIC, UUID, INT, BOOLEAN, TIMESTAMPTZ,
    UUID, DATE, TIMESTAMPTZ
) TO authenticated;
REVOKE EXECUTE ON FUNCTION update_plan_with_price_history(
    UUID, TEXT, NUMERIC, BOOLEAN, INT, UUID, UUID,
    UUID, NUMERIC, UUID, INT, BOOLEAN, TIMESTAMPTZ,
    UUID, DATE, TIMESTAMPTZ
) FROM anon;

-- ============================================================
-- SET PLAN PREPAID
-- A plan's prepaid switch and all its lines change together, and only while
-- no line on the plan holds money (a live collection item). Prepaid lines
-- start on the 1st. The app writes the audit row (no trigger, by design).
-- ============================================================

CREATE OR REPLACE FUNCTION set_plan_prepaid(
    p_plan_id UUID,
    p_prepaid BOOLEAN
)
RETURNS plans
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
    v_tenant_id UUID := current_tenant_id();
    v_plan plans;
BEGIN
    IF v_tenant_id IS NULL THEN
        RAISE EXCEPTION 'No tenant on this session';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM collection_items ci
          JOIN collections co ON co.id = ci.collection_id AND co.voided_at IS NULL
          JOIN charges ch ON ch.id = ci.charge_id
          JOIN customer_plans cp ON cp.id = ch.customer_plan_id
         WHERE cp.plan_id = p_plan_id
    ) THEN
        RAISE EXCEPTION 'prepaid_locked_paid';
    END IF;

    UPDATE plans
       SET prepaid = p_prepaid
     WHERE id = p_plan_id
       AND tenant_id = v_tenant_id
       AND billing_type = 'fixed'
    RETURNING * INTO v_plan;

    IF v_plan.id IS NULL THEN
        RAISE EXCEPTION 'Plan not found';
    END IF;

    UPDATE customer_plans
       SET prepaid = p_prepaid,
           start_date = CASE WHEN p_prepaid
                             THEN date_trunc('month', start_date)::date
                             ELSE start_date END
     WHERE plan_id = p_plan_id
       AND tenant_id = v_tenant_id;

    RETURN v_plan;
END;
$$;

GRANT EXECUTE ON FUNCTION set_plan_prepaid(UUID, BOOLEAN) TO authenticated;
REVOKE EXECUTE ON FUNCTION set_plan_prepaid(UUID, BOOLEAN) FROM anon;

-- ============================================================
-- IMPORT CUSTOMERS (web import from a file, one group of rows per call)
-- One transaction per group: its customers, their service lines and their
-- audit rows land together or not at all, so a failed group leaves nothing
-- half-made and the app can say exactly which rows went in.
-- SECURITY INVOKER: RLS still decides tenant + branch. tenant_id and the
-- actor come from the session, never from the payload. Limits are checked by
-- the app before the first group (billingService.assertQuotas, #149).
-- ============================================================

CREATE OR REPLACE FUNCTION import_customers(
    p_customers JSONB,
    p_lines JSONB,
    p_audit JSONB
)
RETURNS INT
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
    v_tenant_id UUID := current_tenant_id();
    v_count INT;
BEGIN
    IF v_tenant_id IS NULL THEN
        RAISE EXCEPTION 'No tenant on this session';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.users u
        WHERE u.id = auth.uid()
          AND u.role IN ('admin', 'superadmin')
          AND u.active = true
    ) THEN
        RAISE EXCEPTION 'Only an admin may import customers';
    END IF;

    INSERT INTO customers (
        id, name, phone_number, address, area, notes, location_url, branch_id,
        tenant_id, active, is_regular, cancelled_at, portal_password, portal_enabled
    )
    SELECT c.id, c.name, c.phone_number, c.address, c.area, c.notes, c.location_url,
           c.branch_id, v_tenant_id, TRUE, c.is_regular, NULL, NULL, FALSE
    FROM jsonb_to_recordset(p_customers) AS c(
        id UUID, name TEXT, phone_number TEXT, address TEXT, area TEXT, notes TEXT,
        location_url TEXT, branch_id UUID, is_regular BOOLEAN
    );
    GET DIAGNOSTICS v_count = ROW_COUNT;

    INSERT INTO customer_plans (
        id, customer_id, plan_id, start_date, tenant_id, custom_price,
        custom_currency_id, meter_number, start_reading, prepaid
    )
    SELECT l.id, l.customer_id, l.plan_id, l.start_date, v_tenant_id, l.custom_price,
           l.custom_currency_id, l.meter_number, l.start_reading,
           COALESCE(l.prepaid, FALSE)
    FROM jsonb_to_recordset(p_lines) AS l(
        id UUID, customer_id UUID, plan_id UUID, start_date DATE, custom_price NUMERIC,
        custom_currency_id UUID, meter_number TEXT, start_reading NUMERIC, prepaid BOOLEAN
    );

    INSERT INTO audit_logs (
        id, tenant_id, branch_id, table_name, record_id, action, before_data,
        after_data, changed, label, subject, subject_id, actor_user_id,
        actor_username, occurred_at
    )
    SELECT a.id, v_tenant_id, a.branch_id, a.table_name, a.record_id, 'import', NULL,
           a.after_data, NULL, a.label, a.subject, a.subject_id, auth.uid(),
           a.actor_username, a.occurred_at
    FROM jsonb_to_recordset(p_audit) AS a(
        id UUID, branch_id UUID, table_name TEXT, record_id UUID, after_data JSONB,
        label TEXT, subject TEXT, subject_id UUID, actor_username TEXT,
        occurred_at TIMESTAMPTZ
    );

    RETURN v_count;
END;
$$;

GRANT EXECUTE ON FUNCTION import_customers(JSONB, JSONB, JSONB) TO authenticated;
REVOKE EXECUTE ON FUNCTION import_customers(JSONB, JSONB, JSONB) FROM anon;

-- Each customer's newest live hand-over (any kind) — the list's "last paid" fact.
CREATE OR REPLACE FUNCTION customer_last_paid()
RETURNS TABLE (customer_id UUID, last_paid_at TIMESTAMPTZ)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
    SELECT co.customer_id, MAX(co.received_at)
      FROM collections co
     WHERE co.voided_at IS NULL
       AND co.customer_id IS NOT NULL
     GROUP BY co.customer_id;
$$;

GRANT EXECUTE ON FUNCTION customer_last_paid() TO authenticated;
REVOKE EXECUTE ON FUNCTION customer_last_paid() FROM anon, public;

-- Facts for the customer-status function; decides no rule (edge-functions.md).
CREATE OR REPLACE FUNCTION customer_status_facts(
    p_branch_id UUID DEFAULT NULL,
    p_unassigned BOOLEAN DEFAULT FALSE
)
RETURNS json
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
    WITH scoped AS (
        SELECT c.id, c.name, c.phone_number, c.address, c.area,
               c.active, c.is_regular, c.portal_enabled, c.created_at,
               lp.last_paid_at, c.assigned_user_id
          FROM customers c
          LEFT JOIN customer_last_paid() lp ON lp.customer_id = c.id
         WHERE (p_branch_id IS NULL OR c.branch_id = p_branch_id)
           AND (NOT p_unassigned OR c.branch_id IS NULL)
    ),
    lines AS (
        SELECT cp.id, cp.customer_id, cp.start_date, cp.active, cp.plan_id,
               cp.custom_price, cp.custom_currency_id, cp.start_reading,
               cp.prepaid
          FROM customer_plans cp
          JOIN scoped s ON s.id = cp.customer_id
    ),
    line_bills AS (
        SELECT ch.customer_plan_id,
               json_agg(json_build_array(ch.billing_month, ch.duration_months,
                                         ch.amount, b.paid, ch.written_off_at,
                                         ch.computed_amount)
                        ORDER BY ch.billing_month) AS bills
          FROM charges ch
          JOIN charge_balances b ON b.id = ch.id
          JOIN lines l ON l.id = ch.customer_plan_id
         WHERE ch.kind = 'month'
           AND ch.voided_at IS NULL
         GROUP BY ch.customer_plan_id
    ),
    line_skips AS (
        SELECT sm.customer_plan_id,
               json_agg(sm.billing_month ORDER BY sm.billing_month) AS months
          FROM skipped_months sm
          JOIN lines l ON l.id = sm.customer_plan_id
         WHERE sm.skipped
         GROUP BY sm.customer_plan_id
    ),
    debts AS (
        SELECT b.customer_id, b.kind, b.balance, b.paid,
               ch.rate_per_usd_snapshot, ch.customer_plan_id, ch.billing_month
          FROM charge_balances b
          JOIN charges ch ON ch.id = b.id
          JOIN scoped s ON s.id = b.customer_id
         WHERE b.written_off_at IS NULL
           AND b.balance > 0
    )
    SELECT json_build_object(
        'customers', COALESCE((
            SELECT json_agg(json_build_array(s.id, s.name, s.phone_number,
                                             s.address, s.area, s.active,
                                             s.is_regular, s.portal_enabled,
                                             s.created_at, s.last_paid_at,
                                             s.assigned_user_id))
              FROM scoped s), '[]'::json),
        'lines', COALESCE((
            SELECT json_agg(json_build_array(l.id, l.customer_id, l.start_date,
                                             l.active,
                                             COALESCE(lb.bills, '[]'::json),
                                             COALESCE(ls.months, '[]'::json),
                                             l.plan_id, l.custom_price,
                                             l.custom_currency_id,
                                             l.start_reading, l.prepaid))
              FROM lines l
              LEFT JOIN line_bills lb ON lb.customer_plan_id = l.id
              LEFT JOIN line_skips ls ON ls.customer_plan_id = l.id), '[]'::json),
        'debts', COALESCE((
            SELECT json_agg(json_build_array(d.customer_id, d.kind, d.balance,
                                             d.paid, d.rate_per_usd_snapshot,
                                             d.customer_plan_id, d.billing_month))
              FROM debts d), '[]'::json),
        'plans', COALESCE((
            SELECT json_agg(json_build_array(p.id, p.name, p.price,
                                             p.is_custom_price, p.duration_months,
                                             p.currency_id, p.branch_id,
                                             p.tenant_id, p.created_at,
                                             p.billing_type, p.usage_entry,
                                             p.unit_name, p.fee_name,
                                             p.high_usage_percent, p.prepaid))
              FROM plans p), '[]'::json),
        'currencies', COALESCE((
            SELECT json_agg(json_build_array(cu.id, cu.rate_per_usd))
              FROM currencies cu), '[]'::json),
        'planChanges', COALESCE((
            SELECT json_agg(json_build_array(pc.id, pc.plan_id, pc.from_month,
                                             pc.price, pc.currency_id,
                                             pc.duration_months,
                                             pc.is_custom_price, pc.created_at,
                                             pc.fixed_fee))
              FROM plan_price_changes pc), '[]'::json),
        'specialPriceChanges', COALESCE((
            SELECT json_agg(json_build_array(lc.id, lc.customer_id,
                                             lc.customer_plan_id, lc.from_month,
                                             lc.custom_price,
                                             lc.custom_currency_id, lc.created_at))
              FROM line_price_changes lc
              JOIN lines l ON l.id = lc.customer_plan_id), '[]'::json),
        'readings', COALESCE((
            SELECT json_agg(json_build_array(ur.customer_plan_id,
                                             ur.billing_month, ur.reading,
                                             ur.units, ur.old_meter_final,
                                             ur.new_meter_start,
                                             ur.new_meter_number,
                                             ur.recorded_at))
              FROM usage_readings ur
              JOIN lines l ON l.id = ur.customer_plan_id
             WHERE ur.voided_at IS NULL), '[]'::json)
    );
$$;

GRANT EXECUTE ON FUNCTION customer_status_facts(UUID, BOOLEAN) TO authenticated;
REVOKE EXECUTE ON FUNCTION customer_status_facts(UUID, BOOLEAN) FROM anon, public;

-- ============================================================
-- CUSTOM ACCESS TOKEN HOOK
-- Injects tenant_id into the JWT so RLS can use current_tenant_id().
-- After creating this function, enable it in:
-- Dashboard → Authentication → Hooks → "Customize access token (JWT) claims"
-- ============================================================

CREATE OR REPLACE FUNCTION public.custom_access_token_hook(event jsonb)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
AS $$
DECLARE
  claims jsonb;
  user_tenant_id uuid;
BEGIN
  SELECT tenant_id INTO user_tenant_id
  FROM public.users
  WHERE id = (event ->> 'user_id')::uuid;

  claims := event -> 'claims';

  IF user_tenant_id IS NOT NULL THEN
    claims := jsonb_set(claims, '{tenant_id}', to_jsonb(user_tenant_id::text));
  END IF;

  RETURN jsonb_set(event, '{claims}', claims);
END;
$$;

GRANT EXECUTE ON FUNCTION public.custom_access_token_hook TO supabase_auth_admin;
REVOKE EXECUTE ON FUNCTION public.custom_access_token_hook FROM authenticated, anon, public;

-- ============================================================
-- RLS POLICIES
-- ============================================================

-- Drop the old non-branch-aware policies before recreating them.
-- These were tenant-only — branch awareness is layered in below.
DROP POLICY IF EXISTS customers_all ON customers;
DROP POLICY IF EXISTS customer_plans_all ON customer_plans;
DROP POLICY IF EXISTS plans_all     ON plans;
DROP POLICY IF EXISTS users_select  ON users;
DROP POLICY IF EXISTS users_insert  ON users;
DROP POLICY IF EXISTS users_update  ON users;

DO $$ BEGIN

    -- ── TENANTS ──────────────────────────────────────────────
    -- App users can read their own tenant row — also while it is turned off,
    -- so the app can show "organization inactive" (current_tenant_id() is
    -- NULL then, hence the raw JWT claim).
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'tenants' AND policyname = 'tenants_select_own'
    ) THEN
        CREATE POLICY tenants_select_own ON tenants
            FOR SELECT USING (id = (auth.jwt() ->> 'tenant_id')::uuid);
    END IF;

    -- No UPDATE policy: tenants is read-only to the app. customer_allowance,
    -- plan_allowance and price_per_plan_usd move only through the service role.

    -- ── CUSTOMER REQUESTS ────────────────────────────────────
    -- Every member reads, so the settings card can show the pending row.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'customer_requests' AND policyname = 'customer_requests_select'
    ) THEN
        CREATE POLICY customer_requests_select ON customer_requests
            FOR SELECT USING (tenant_id = current_tenant_id());
    END IF;

    -- Admins raise a request for their own tenant. It may only ever be born
    -- pending and undecided; the partial unique index caps it at one.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'customer_requests' AND policyname = 'customer_requests_insert'
    ) THEN
        CREATE POLICY customer_requests_insert ON customer_requests
            FOR INSERT
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND status = 'pending'
                AND granted_count IS NULL
                AND decided_at IS NULL
                AND decided_by IS NULL
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

    -- Edit the pending number, or cancel it. USING says WHICH rows may be
    -- touched (only still-pending ones); WITH CHECK says what they may BECOME —
    -- an edit or a cancel, never a self-accept.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'customer_requests' AND policyname = 'customer_requests_update'
    ) THEN
        CREATE POLICY customer_requests_update ON customer_requests
            FOR UPDATE
            USING (
                tenant_id = current_tenant_id()
                AND status = 'pending'
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND status IN ('pending', 'cancelled')
                AND granted_count IS NULL
                AND decided_by IS NULL
            );
    END IF;

    -- ── APP OPTIONS ──────────────────────────────────────────
    -- Global, non-tenant config (e.g. LiraRate, feature flags, support
    -- contact). Readable by everyone (anon + authenticated) because the
    -- login screen shows the support and legal links before sign-in. No write
    -- policy exists, so only service_role (which bypasses RLS — used by
    -- SuperAdminWeb and the create-tenant Edge Function) can mutate.
    -- (Drop+create so the role set updates on existing deployments.)
    DROP POLICY IF EXISTS app_options_select ON app_options;
    CREATE POLICY app_options_select ON app_options
        FOR SELECT
        TO anon, authenticated
        USING (TRUE);

    -- ── TENANT SETTINGS ──────────────────────────────────────
    -- Every member of the tenant reads them (they drive shared behavior like
    -- the unpaid rule), but only admins may write.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'tenant_settings' AND policyname = 'tenant_settings_select'
    ) THEN
        CREATE POLICY tenant_settings_select ON tenant_settings
            FOR SELECT USING (tenant_id = current_tenant_id());
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'tenant_settings' AND policyname = 'tenant_settings_write'
    ) THEN
        CREATE POLICY tenant_settings_write ON tenant_settings
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

    -- ── CURRENCIES ───────────────────────────────────────────
    -- Tenant-wide; not branch-scoped.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'currencies' AND policyname = 'currencies_all'
    ) THEN
        CREATE POLICY currencies_all ON currencies
            FOR ALL
            USING     (tenant_id = current_tenant_id())
            WITH CHECK (tenant_id = current_tenant_id());
    END IF;

    -- ── BRANCHES ─────────────────────────────────────────────
    -- All tenant members can SELECT branches (the list is needed to render
    -- assignment dropdowns even for branch-scoped users). Mutation is
    -- restricted at the app layer (admin-only).
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'branches' AND policyname = 'branches_all'
    ) THEN
        CREATE POLICY branches_all ON branches
            FOR ALL
            USING     (tenant_id = current_tenant_id())
            WITH CHECK (tenant_id = current_tenant_id());
    END IF;

    -- ── USERS ────────────────────────────────────────────────
    -- SELECT is branch-SHARED, like products_select: a branch-scoped user sees
    -- their own branch PLUS the unassigned (branch_id IS NULL) tenant-wide
    -- admins and the owner. Those people collect money inside every branch, so
    -- hiding their rows left every bill they settled crediting nobody: the
    -- collector name, the money-received card, the collector filter, the audit
    -- actor filter and the wallet holder all read "Unknown".
    -- INSERT/UPDATE stay branch-OWNED: reading a tenant-wide colleague is not
    -- permission to create or edit one.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'users' AND policyname = 'users_select'
    ) THEN
        CREATE POLICY users_select ON users
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- Your own row stays readable while the tenant is turned off, so login
    -- reaches the "organization inactive" screen instead of failing.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'users' AND policyname = 'users_select_self'
    ) THEN
        CREATE POLICY users_select_self ON users
            FOR SELECT USING (id = auth.uid());
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'users' AND policyname = 'users_insert'
    ) THEN
        CREATE POLICY users_insert ON users
            FOR INSERT WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'users' AND policyname = 'users_update'
    ) THEN
        CREATE POLICY users_update ON users
            FOR UPDATE
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── PLANS ────────────────────────────────────────────────
    -- Plans use SHARED-CATALOG semantics: branch_id IS NULL means
    -- "available to every branch" (visible to everyone). Branch-scoped
    -- users see shared plans + their own branch plans.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'plans' AND policyname = 'plans_select'
    ) THEN
        CREATE POLICY plans_select ON plans
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- Branch-scoped admins can only create/modify plans for their own branch
    -- (cannot create shared plans). Tenant-wide admins can do either.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'plans' AND policyname = 'plans_modify'
    ) THEN
        CREATE POLICY plans_modify ON plans
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── CUSTOMERS ────────────────────────────────────────────
    -- Strict isolation: branch_id IS NULL is UNASSIGNED — visible only
    -- to tenant-wide admins. Branch-scoped users never see unassigned.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'customers' AND policyname = 'customers_all'
    ) THEN
        CREATE POLICY customers_all ON customers
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── CUSTOMER PLANS (service lines) ───────────────────────
    -- No own branch_id; inherit from the owning customer, exactly like
    -- charges. Tenant-wide users see all; branch-scoped users only see
    -- lines whose customer.branch_id matches theirs.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'customer_plans' AND policyname = 'customer_plans_all'
    ) THEN
        CREATE POLICY customer_plans_all ON customer_plans
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = customer_plans.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = customer_plans.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            );
    END IF;

    -- ── CHARGES ──────────────────────────────────────────────
    -- A charge inherits its branch from the owning customer, the way payments
    -- and custom_debts did — so a customer moved to another branch takes their
    -- bills with them. Its own branch_id is consulted ONLY for a walk-in sale
    -- charge, which has no customer to inherit from.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'charges' AND policyname = 'charges_all'
    ) THEN
        CREATE POLICY charges_all ON charges
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = charges.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                    OR (charges.customer_id IS NULL
                        AND charges.branch_id = current_branch_id())
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = charges.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                    OR (charges.customer_id IS NULL
                        AND charges.branch_id = current_branch_id())
                )
            );
    END IF;

    -- ── COLLECTIONS ──────────────────────────────────────────
    -- Same branch rule as charges: via the customer, own branch_id only for a
    -- walk-in sale's cash.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'collections' AND policyname = 'collections_all'
    ) THEN
        CREATE POLICY collections_all ON collections
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = collections.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                    OR (collections.customer_id IS NULL
                        AND collections.branch_id = current_branch_id())
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = collections.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                    OR (collections.customer_id IS NULL
                        AND collections.branch_id = current_branch_id())
                )
            );
    END IF;

    -- ── COLLECTION ITEMS ─────────────────────────────────────
    -- No own branch_id: inherited via the parent collection, exactly like
    -- sale_items inherit via the parent sale.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'collection_items' AND policyname = 'collection_items_all'
    ) THEN
        CREATE POLICY collection_items_all ON collection_items
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM collections co
                    WHERE co.id = collection_items.collection_id
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM collections co
                    WHERE co.id = collection_items.collection_id
                )
            );
    END IF;

    -- ── PRODUCTS ─────────────────────────────────────────────
    -- Identical semantics to plans: shared catalog (branch_id IS NULL)
    -- visible to everyone in the tenant; branch-specific visible to that
    -- branch + tenant-wide admins. Branch-scoped admins cannot create
    -- shared products (WITH CHECK forces branch match).
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'products' AND policyname = 'products_select'
    ) THEN
        CREATE POLICY products_select ON products
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'products' AND policyname = 'products_modify'
    ) THEN
        CREATE POLICY products_modify ON products
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── SERVICES ─────────────────────────────────────────────
    -- Identical semantics to products: shared price list (branch_id IS NULL)
    -- visible to everyone in the tenant; branch-specific visible to that
    -- branch + tenant-wide admins. Not admin-only on purpose — a collector
    -- adds a service from the sale form the same way they add a product.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'services' AND policyname = 'services_select'
    ) THEN
        CREATE POLICY services_select ON services
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'services' AND policyname = 'services_modify'
    ) THEN
        CREATE POLICY services_modify ON services
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── SALES ────────────────────────────────────────────────
    -- Tenant-wide users see everything. Branch-scoped users only see
    -- sales recorded in their own branch. Walk-in sales (customer_id IS NULL)
    -- are scoped via sales.branch_id, not the customer.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'sales' AND policyname = 'sales_all'
    ) THEN
        CREATE POLICY sales_all ON sales
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── SALE ITEMS ───────────────────────────────────────────
    -- No own branch_id; inherit from the parent sale, exactly like collection_items
    -- inherit from the customer. Tenant-wide users see all; branch-scoped users
    -- only see lines whose parent sale.branch_id matches theirs.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'sale_items' AND policyname = 'sale_items_all'
    ) THEN
        CREATE POLICY sale_items_all ON sale_items
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM sales s
                    WHERE s.id = sale_items.sale_id
                    AND (
                        current_branch_id() IS NULL
                        OR s.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM sales s
                    WHERE s.id = sale_items.sale_id
                    AND (
                        current_branch_id() IS NULL
                        OR s.branch_id = current_branch_id()
                    )
                )
            );
    END IF;

    -- ── STOCK MOVEMENTS ──────────────────────────────────────
    -- No own branch_id; inherit from the parent product. Mirrors products_select:
    -- a branch-scoped user reaches their own branch's products AND shared ones.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'stock_movements' AND policyname = 'stock_movements_all'
    ) THEN
        CREATE POLICY stock_movements_all ON stock_movements
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM products p
                    WHERE p.id = stock_movements.product_id
                    AND (
                        current_branch_id() IS NULL
                        OR p.branch_id IS NULL
                        OR p.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM products p
                    WHERE p.id = stock_movements.product_id
                    AND (
                        current_branch_id() IS NULL
                        OR p.branch_id IS NULL
                        OR p.branch_id = current_branch_id()
                    )
                )
            );
    END IF;


    -- ── EXPENSES ─────────────────────────────────────────────
    -- ADMINS ONLY, read and write: rent and salaries are not staff business.
    -- Owns its branch_id (the `sales` shape, not the customer-inherited one),
    -- and a NULL branch is a company-wide expense every admin can see.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'expenses' AND policyname = 'expenses_all'
    ) THEN
        CREATE POLICY expenses_all ON expenses
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
                AND (
                    branch_id IS NULL
                    OR current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
                AND (
                    branch_id IS NULL
                    OR current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- ── SKIPPED MONTHS ───────────────────────────────────────
    -- Same branch-via-customer inheritance as charges / collections.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'skipped_months' AND policyname = 'skipped_months_all'
    ) THEN
        CREATE POLICY skipped_months_all ON skipped_months
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = skipped_months.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = skipped_months.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            );
    END IF;

    -- ── USAGE READINGS ───────────────────────────────────────
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'usage_readings' AND policyname = 'usage_readings_all'
    ) THEN
        CREATE POLICY usage_readings_all ON usage_readings
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = usage_readings.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = usage_readings.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            );
    END IF;

    -- ── PLAN PRICE CHANGES ───────────────────────────────────
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'plan_price_changes' AND policyname = 'plan_price_changes_select'
    ) THEN
        CREATE POLICY plan_price_changes_select ON plan_price_changes
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM plans p
                    WHERE p.id = plan_price_changes.plan_id
                      AND (
                          current_branch_id() IS NULL
                          OR p.branch_id IS NULL
                          OR p.branch_id = current_branch_id()
                      )
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'plan_price_changes' AND policyname = 'plan_price_changes_modify'
    ) THEN
        CREATE POLICY plan_price_changes_modify ON plan_price_changes
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM plans p
                    WHERE p.id = plan_price_changes.plan_id
                      AND (
                          current_branch_id() IS NULL
                          OR p.branch_id = current_branch_id()
                      )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM plans p
                    WHERE p.id = plan_price_changes.plan_id
                      AND (
                          current_branch_id() IS NULL
                          OR p.branch_id = current_branch_id()
                      )
                )
            );
    END IF;

    -- ── LINE PRICE CHANGES ───────────────────────────────────
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'line_price_changes' AND policyname = 'line_price_changes_all'
    ) THEN
        CREATE POLICY line_price_changes_all ON line_price_changes
            FOR ALL
            USING (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = line_price_changes.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            )
            WITH CHECK (
                tenant_id = current_tenant_id()
                AND (
                    current_branch_id() IS NULL
                    OR EXISTS (
                        SELECT 1 FROM customers c
                        WHERE c.id = line_price_changes.customer_id
                          AND c.branch_id = current_branch_id()
                    )
                )
            );
    END IF;

    -- ── EXCEPTION LOGS ───────────────────────────────────────
    -- Flat debug/audit log, not branch-owned. Tenant-scoped read/write;
    -- rows with a NULL tenant_id (pre-auth errors) are also visible/insertable
    -- since there is no tenant to scope them to.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'exception_logs' AND policyname = 'exception_logs_all'
    ) THEN
        CREATE POLICY exception_logs_all ON exception_logs
            FOR ALL
            USING (tenant_id = current_tenant_id() OR tenant_id IS NULL)
            WITH CHECK (tenant_id = current_tenant_id() OR tenant_id IS NULL);
    END IF;

    -- ── AUDIT LOGS ───────────────────────────────────────────
    -- Read: ADMINS ONLY — the trail exists to settle staff-vs-admin disputes, so
    -- staff must not read it. Branch-aware via the row's own denormalized
    -- branch_id (NULL = a tenant-wide record, visible to every admin).
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'audit_logs' AND policyname = 'audit_logs_select'
    ) THEN
        CREATE POLICY audit_logs_select ON audit_logs
            FOR SELECT
            USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
                AND (
                    branch_id IS NULL
                    OR current_branch_id() IS NULL
                    OR branch_id = current_branch_id()
                )
            );
    END IF;

    -- Write: EVERY tenant member inserts — a staff device must be able to push
    -- its own trail even though it can never read one back.
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'audit_logs' AND policyname = 'audit_logs_insert'
    ) THEN
        CREATE POLICY audit_logs_insert ON audit_logs
            FOR INSERT
            WITH CHECK (tenant_id = current_tenant_id());
    END IF;

    -- No UPDATE and no DELETE policy ON PURPOSE: the trail is append-only from
    -- the client and cannot be edited or erased from the app (same "absence of a
    -- policy = service_role only" idiom as app_options). This is why the sync
    -- pushes audit_logs with ON CONFLICT DO NOTHING — see TableSpec.appendOnly.

END $$;

-- ============================================================
-- SETUP NOTES (READ BEFORE DEPLOYING)
-- ============================================================

-- 1. JWT CLAIM SETUP (REQUIRED)
--    The current_tenant_id() function reads 'tenant_id' from the JWT.
--    You must add this claim via a Supabase Auth Hook:
--    Dashboard → Authentication → Hooks → "Customize access token (JWT) claims"
--    The hook should look up auth.uid() in public.users and return tenant_id.
--    Without this, RLS will block all queries silently (returns empty, not error).

-- 1b. ONE-OFF AFTER THE PER-CUSTOMER PRICING CHANGE (RUN ONCE, NOT PART OF THIS
--    SCRIPT). customer_allowance defaults to 30, so a live tenant that already
--    has more active customers than that would be hard-blocked the moment this
--    ships. Lift every allowance to at least the current count, once:
--
--        UPDATE tenants t
--        SET customer_allowance = GREATEST(
--                t.customer_allowance,
--                (SELECT COUNT(*) FROM customers c
--                  WHERE c.tenant_id = t.id AND c.active));
--
--    Do NOT re-run it: it would silently re-raise the allowance of any tenant
--    that has grown past it since.

-- 2. SAAS BILLING (READ)
--    The tenant pays the SaaS owner per ACTIVE SERVICE LINE per month:
--    tenants.price_per_plan_usd is the rate and tenants.plan_allowance caps how
--    many lines they may hold. tenants.customer_allowance is a SECOND cap, on
--    the people themselves, and plan_allowance can never sit below it
--    (chk_tenants_plan_allowance_floor). All three are owner-only — no UPDATE
--    policy on tenants, plus trg_tenants_guard_billing.
--    To grow, an admin inserts a customer_requests row asking for more
--    customers, more lines or both (min 10 across the two, one pending at a
--    time); the owner grants it with accept_customer_request(). To shrink, the
--    admin calls lower_allowances() themselves.
--    `plans` is unrelated: those are the tenant's own customer packages.

-- 3. LEDGER INTEGRITY (charges + collections + collection_items)
--    A CHARGE is what is owed; a COLLECTION is money handed over; a
--    COLLECTION_ITEM says which charge that money paid. What has been paid is
--    NEVER a column — it is SUM(collection_items), exposed by charge_balances.
--    One bill can take many collections (installments) and one collection can
--    settle many bills (the oldest-first waterfall) — that many-to-many is why
--    the middle table exists.
--    charges.amount is a SNAPSHOT with its own frozen currency + rate. Never
--    recompute it from plan.price or a product price.
--    billing_month MUST be YYYY-MM-01 (chk_charges_billing_month_first_day), and
--    uq_charges_line_month is per SERVICE LINE — a customer with several lines
--    is billed for each independently.
--    A month charge is created LAZILY, only when money first touches the month;
--    an untouched unpaid month has no row and is computed by buildMonthGrid.
--    Voiding a COLLECTION un-applies all its items at once and every balance it
--    touched comes back on its own. Voiding a CHARGE says the bill was a
--    mistake; writing one off says it is real but lost. Nothing is ever deleted.

-- 4. CUSTOMER DEACTIVATION
--    Never DELETE a customer. Set active = false and cancelled_at = NOW().
--    The chk_customer_cancelled_consistency constraint enforces both fields
--    are set together.

-- 5. RLS IS THE PRIMARY TENANT GUARD
--    App-level tenant_id filtering is secondary. RLS alone is enough,
--    but the app filters by tenant_id too for defence in depth.
--    Never call supabase.rpc() with SECURITY DEFINER unless you've audited it.

-- 6. BRANCHES (multi-location support)
--    Branches live INSIDE a tenant. Tenant isolation stays in current_tenant_id();
--    branch isolation layers on top via current_branch_id().
--
--    users.branch_id       NULL = tenant-wide admin (sees all branches + unassigned)
--                          NOT NULL = scoped to that branch only
--    customers.branch_id   NULL = UNASSIGNED (visible only to tenant-wide admins)
--                          NOT NULL = belongs to that branch (visible to that branch's staff)
--    plans.branch_id       NULL = SHARED (visible to everyone in the tenant)
--                          NOT NULL = branch-specific (only that branch sees it)
--    charges / collections Inherit from customers.branch_id via JOIN. Their own
--                          branch_id is read ONLY for a customer-less walk-in
--                          sale row, which has nothing to inherit from.
--
--    Single-branch tenants leave branch_id NULL on every row — the feature is invisible.
--    Branch-scoped admins cannot create shared plans (WITH CHECK enforces branch match).

-- ============================================================
-- OFFLINE-FIRST SYNC SUPPORT
-- Server-authoritative updated_at drives the native app's incremental pull
-- (WHERE updated_at > last_pulled_at, latest-updated_at-wins). See docs/offline.md.
-- Placed at the end so every referenced table already exists.
-- ============================================================

-- Server-authoritative updated_at for the tables defined above.
CREATE OR REPLACE TRIGGER trg_sales_updated_at
    BEFORE UPDATE ON sales
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_charges_updated_at
    BEFORE UPDATE ON charges
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_collections_updated_at
    BEFORE UPDATE ON collections
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_collection_items_updated_at
    BEFORE UPDATE ON collection_items
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_expenses_updated_at
    BEFORE UPDATE ON expenses
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_skipped_months_updated_at
    BEFORE UPDATE ON skipped_months
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_usage_readings_updated_at
    BEFORE UPDATE ON usage_readings
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_plan_price_changes_updated_at
    BEFORE UPDATE ON plan_price_changes
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_line_price_changes_updated_at
    BEFORE UPDATE ON line_price_changes
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

CREATE OR REPLACE TRIGGER trg_exception_logs_updated_at
    BEFORE UPDATE ON exception_logs
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- audit_logs is append-only, so this never actually fires from the app (no
-- UPDATE policy exists). It is here so the pull cursor stays server-authoritative
-- if service_role ever touches a row.
CREATE OR REPLACE TRIGGER trg_audit_logs_updated_at
    BEFORE UPDATE ON audit_logs
    FOR EACH ROW
    EXECUTE FUNCTION set_updated_at();

-- NOTE: no tombstone table/triggers. The native client propagates hard deletes
-- itself: it pushes a real DELETE for locally-removed rows and, on pull, drops
-- any local row that no longer exists on the server (see sync.ts reconcileDeletes).

-- ============================================================
-- WHATSAPP CLOUD API
-- Each tenant connects its OWN WhatsApp Business Account through Meta's
-- Embedded Signup and pays Meta directly. Every table here is SERVER-ONLY:
-- written by the whatsapp-* Edge Functions (service role), read by tenant
-- admins through RLS, and deliberately NOT mirrored offline (docs/offline.md).
-- Full design: docs/whatsapp.md.
-- ============================================================

CREATE TABLE IF NOT EXISTS whatsapp_accounts ();

ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_accounts_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS waba_id TEXT NOT NULL;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS phone_number_id TEXT NOT NULL;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS business_id TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS display_phone_number TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS verified_name TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS default_region TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS is_coexistence BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'connected'
    CONSTRAINT chk_whatsapp_accounts_status CHECK (status IN ('connected', 'needs_attention', 'disconnected'));
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS attention_code TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS quality_rating TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS messaging_limit_tier TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS name_status TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS consent_confirmed_by UUID
    CONSTRAINT fk_whatsapp_accounts_consent_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS consent_confirmed_at TIMESTAMPTZ;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS connected_by UUID
    CONSTRAINT fk_whatsapp_accounts_connected_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS connected_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS disconnected_by UUID
    CONSTRAINT fk_whatsapp_accounts_disconnected_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS disconnected_at TIMESTAMPTZ;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS disconnect_reason TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS history_sync_started_at TIMESTAMPTZ;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS app_id TEXT;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS webhook_auto BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_accounts ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_accounts_live_tenant
    ON whatsapp_accounts (tenant_id) WHERE status <> 'disconnected';
CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_accounts_live_phone
    ON whatsapp_accounts (phone_number_id) WHERE status <> 'disconnected';
CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_accounts_tenant_phone
    ON whatsapp_accounts (tenant_id, phone_number_id);
CREATE INDEX IF NOT EXISTS idx_whatsapp_accounts_waba ON whatsapp_accounts (waba_id);

-- The Meta token, register PIN and own-app secret, AES-256-GCM encrypted by the Edge
-- Functions. RLS on with NO policy = service role only. Removed on disconnect.
CREATE TABLE IF NOT EXISTS whatsapp_credentials ();

ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS account_id UUID PRIMARY KEY
    CONSTRAINT fk_whatsapp_credentials_account REFERENCES whatsapp_accounts(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_credentials_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS access_token_enc TEXT NOT NULL;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS pin_enc TEXT;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS app_secret_enc TEXT;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS key_version INT NOT NULL DEFAULT 1;
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_credentials ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- One-time links that carry a tenant admin from the app to the web signup page.
-- Only the SHA-256 of the link token is stored. Service role only.
CREATE TABLE IF NOT EXISTS whatsapp_connect_sessions ();

ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_connect_sessions_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS created_by UUID
    CONSTRAINT fk_whatsapp_connect_sessions_user REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS token_hash TEXT NOT NULL UNIQUE;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ NOT NULL;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS used_at TIMESTAMPTZ;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS pending_token_enc TEXT;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS pending_waba_id TEXT;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS pending_phone_number_id TEXT;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS pending_business_id TEXT;
ALTER TABLE whatsapp_connect_sessions ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE TABLE IF NOT EXISTS whatsapp_templates ();

ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_templates_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS account_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_templates_account REFERENCES whatsapp_accounts(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS meta_template_id TEXT;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS name TEXT NOT NULL;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS language TEXT NOT NULL;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS category TEXT;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'PENDING';
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS rejection_reason TEXT;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS parameter_format TEXT NOT NULL DEFAULT 'named'
    CONSTRAINT chk_whatsapp_templates_format CHECK (parameter_format IN ('named', 'positional'));
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS body_text TEXT;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS params JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS purpose TEXT;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS is_sijil BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS supported BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS last_synced_at TIMESTAMPTZ;
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_templates ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_templates_name_language
    ON whatsapp_templates (account_id, name, language);

-- One row per message: its history AND its place in the send queue.
-- variables holds the filled-in values only until Meta accepts the message.
CREATE TABLE IF NOT EXISTS whatsapp_messages ();

ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_messages_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS account_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_messages_account REFERENCES whatsapp_accounts(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS branch_id UUID
    CONSTRAINT fk_whatsapp_messages_branch REFERENCES branches(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS customer_id UUID
    CONSTRAINT fk_whatsapp_messages_customer REFERENCES customers(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS batch_id UUID NOT NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS sent_by UUID
    CONSTRAINT fk_whatsapp_messages_sent_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS template_id UUID
    CONSTRAINT fk_whatsapp_messages_template REFERENCES whatsapp_templates(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS template_name TEXT NOT NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS language TEXT NOT NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS purpose TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS to_phone_e164 TEXT NOT NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS variables JSONB;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS idempotency_key TEXT NOT NULL;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'queued'
    CONSTRAINT chk_whatsapp_messages_status CHECK (status IN (
        'queued', 'sending', 'unknown', 'accepted', 'sent', 'delivered', 'read', 'failed', 'cancelled'));
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS attempts INT NOT NULL DEFAULT 0;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS locked_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS wamid TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS recipient_user_id TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS error_code INT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS error_title TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS error_key TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS pricing_category TEXT;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS billable BOOLEAN;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS queued_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS accepted_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS sent_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS read_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS failed_at TIMESTAMPTZ;
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_messages ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_messages_idempotency
    ON whatsapp_messages (tenant_id, idempotency_key);
CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_messages_wamid
    ON whatsapp_messages (wamid) WHERE wamid IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_whatsapp_messages_due
    ON whatsapp_messages (next_attempt_at) WHERE status = 'queued';
CREATE INDEX IF NOT EXISTS idx_whatsapp_messages_tenant_created
    ON whatsapp_messages (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_whatsapp_messages_account_phone
    ON whatsapp_messages (account_id, to_phone_e164, created_at DESC);
-- The worker counts numbers reached in the last 24 h before every batch.
CREATE INDEX IF NOT EXISTS idx_whatsapp_messages_account_accepted
    ON whatsapp_messages (account_id, accepted_at) WHERE accepted_at IS NOT NULL;

-- A number that must not be messaged: a STOP reply, or an admin's choice.
-- Cleared softly (cleared_at), never deleted.
CREATE TABLE IF NOT EXISTS whatsapp_opt_outs ();

ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS id UUID PRIMARY KEY DEFAULT uuid_generate_v4();
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS tenant_id UUID NOT NULL
    CONSTRAINT fk_whatsapp_opt_outs_tenant REFERENCES tenants(id) ON DELETE CASCADE;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS phone_e164 TEXT NOT NULL;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS customer_id UUID
    CONSTRAINT fk_whatsapp_opt_outs_customer REFERENCES customers(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS source TEXT NOT NULL
    CONSTRAINT chk_whatsapp_opt_outs_source CHECK (source IN ('stop_reply', 'admin'));
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS created_by UUID
    CONSTRAINT fk_whatsapp_opt_outs_created_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS cleared_at TIMESTAMPTZ;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS cleared_by UUID
    CONSTRAINT fk_whatsapp_opt_outs_cleared_by REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE whatsapp_opt_outs ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS uq_whatsapp_opt_outs_live
    ON whatsapp_opt_outs (tenant_id, phone_e164) WHERE cleared_at IS NULL;

CREATE OR REPLACE TRIGGER trg_whatsapp_accounts_updated_at
    BEFORE UPDATE ON whatsapp_accounts FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER trg_whatsapp_credentials_updated_at
    BEFORE UPDATE ON whatsapp_credentials FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER trg_whatsapp_templates_updated_at
    BEFORE UPDATE ON whatsapp_templates FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER trg_whatsapp_messages_updated_at
    BEFORE UPDATE ON whatsapp_messages FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE OR REPLACE TRIGGER trg_whatsapp_opt_outs_updated_at
    BEFORE UPDATE ON whatsapp_opt_outs FOR EACH ROW EXECUTE FUNCTION set_updated_at();

ALTER TABLE whatsapp_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_connect_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE whatsapp_opt_outs ENABLE ROW LEVEL SECURITY;

-- Admins read; nobody writes from the client (no INSERT/UPDATE/DELETE policy).
-- whatsapp_credentials and whatsapp_connect_sessions have no policy at all.
DO $$ BEGIN

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'whatsapp_accounts' AND policyname = 'whatsapp_accounts_select'
    ) THEN
        CREATE POLICY whatsapp_accounts_select ON whatsapp_accounts
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'whatsapp_templates' AND policyname = 'whatsapp_templates_select'
    ) THEN
        CREATE POLICY whatsapp_templates_select ON whatsapp_templates
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'whatsapp_messages' AND policyname = 'whatsapp_messages_select'
    ) THEN
        CREATE POLICY whatsapp_messages_select ON whatsapp_messages
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND (current_branch_id() IS NULL OR branch_id = current_branch_id())
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'whatsapp_opt_outs' AND policyname = 'whatsapp_opt_outs_select'
    ) THEN
        CREATE POLICY whatsapp_opt_outs_select ON whatsapp_opt_outs
            FOR SELECT USING (
                tenant_id = current_tenant_id()
                AND EXISTS (
                    SELECT 1 FROM public.users u
                    WHERE u.id = auth.uid()
                      AND u.role IN ('admin', 'superadmin')
                      AND u.active = true
                )
            );
    END IF;

END $$;

-- Order a status may only move forward in; a late or repeated webhook never moves it back.
CREATE OR REPLACE FUNCTION whatsapp_status_rank(p_status TEXT)
RETURNS INT
LANGUAGE SQL
IMMUTABLE
AS $$
    SELECT CASE p_status
        WHEN 'queued' THEN 0
        WHEN 'sending' THEN 1
        WHEN 'unknown' THEN 2
        WHEN 'accepted' THEN 3
        WHEN 'sent' THEN 4
        WHEN 'delivered' THEN 5
        WHEN 'read' THEN 6
        WHEN 'failed' THEN 7
        WHEN 'cancelled' THEN 8
        ELSE -1
    END;
$$;

-- Hands the worker the next due rows exactly once (SKIP LOCKED), after parking
-- crashed sends as 'unknown' (never re-sent) and expiring day-old queued rows.
CREATE OR REPLACE FUNCTION whatsapp_claim_messages(p_limit INT, p_tenant_id UUID DEFAULT NULL)
RETURNS SETOF whatsapp_messages
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE whatsapp_messages
       SET status = 'unknown', locked_at = NULL, error_key = 'unknown_outcome', variables = NULL
     WHERE status = 'sending' AND locked_at < NOW() - INTERVAL '10 minutes';

    UPDATE whatsapp_messages
       SET status = 'cancelled', error_key = 'expired', variables = NULL
     WHERE status = 'queued' AND queued_at < NOW() - INTERVAL '24 hours';

    RETURN QUERY
    UPDATE whatsapp_messages m
       SET status = 'sending', locked_at = NOW(), attempts = m.attempts + 1
     WHERE m.id IN (
        SELECT q.id
          FROM whatsapp_messages q
          JOIN whatsapp_accounts a ON a.id = q.account_id AND a.status = 'connected'
         WHERE q.status = 'queued'
           AND q.next_attempt_at <= NOW()
           AND (p_tenant_id IS NULL OR q.tenant_id = p_tenant_id)
         ORDER BY q.next_attempt_at, q.created_at
         LIMIT p_limit
         FOR UPDATE OF q SKIP LOCKED
     )
    RETURNING m.*;
END;
$$;

-- Applies one Meta status webhook idempotently. Matches on the wamid, or on our
-- own row id (biz_opaque_callback_data) when the wamid was never saved. It also
-- fills accepted_at, so an 'unknown' send Meta confirms counts toward the daily tier.
CREATE OR REPLACE FUNCTION whatsapp_apply_status(
    p_account_id UUID,
    p_wamid TEXT,
    p_callback_id TEXT,
    p_status TEXT,
    p_at TIMESTAMPTZ,
    p_error_code INT,
    p_error_title TEXT,
    p_error_key TEXT,
    p_pricing_category TEXT,
    p_billable BOOLEAN,
    p_recipient_user_id TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_id UUID;
BEGIN
    IF whatsapp_status_rank(p_status) < 4 THEN
        RETURN FALSE;
    END IF;

    SELECT id INTO v_id FROM whatsapp_messages
     WHERE account_id = p_account_id AND wamid = p_wamid;

    IF v_id IS NULL
       AND p_callback_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
        UPDATE whatsapp_messages SET wamid = p_wamid
         WHERE account_id = p_account_id AND id = p_callback_id::uuid AND wamid IS NULL
        RETURNING id INTO v_id;
    END IF;

    IF v_id IS NULL THEN
        RETURN FALSE;
    END IF;

    UPDATE whatsapp_messages SET
        status = CASE WHEN whatsapp_status_rank(p_status) > whatsapp_status_rank(status)
                      THEN p_status ELSE status END,
        accepted_at = CASE WHEN p_status IN ('sent', 'delivered', 'read')
                           THEN COALESCE(accepted_at, p_at) ELSE accepted_at END,
        sent_at = CASE WHEN p_status IN ('sent', 'delivered', 'read')
                       THEN COALESCE(sent_at, p_at) ELSE sent_at END,
        delivered_at = CASE WHEN p_status IN ('delivered', 'read')
                            THEN COALESCE(delivered_at, p_at) ELSE delivered_at END,
        read_at = CASE WHEN p_status = 'read' THEN COALESCE(read_at, p_at) ELSE read_at END,
        failed_at = CASE WHEN p_status = 'failed' THEN COALESCE(failed_at, p_at) ELSE failed_at END,
        error_code = CASE WHEN p_status = 'failed' THEN COALESCE(p_error_code, error_code) ELSE error_code END,
        error_title = CASE WHEN p_status = 'failed' THEN COALESCE(p_error_title, error_title) ELSE error_title END,
        error_key = CASE WHEN p_status = 'failed' THEN COALESCE(p_error_key, error_key) ELSE error_key END,
        pricing_category = COALESCE(p_pricing_category, pricing_category),
        billable = COALESCE(p_billable, billable),
        recipient_user_id = COALESCE(p_recipient_user_id, recipient_user_id),
        locked_at = NULL,
        variables = NULL
     WHERE id = v_id;

    RETURN TRUE;
END;
$$;

-- Distinct numbers this account reached in the last 24 h, for Meta's daily tier.
CREATE OR REPLACE FUNCTION whatsapp_reached_last_day(p_account_id UUID)
RETURNS INT
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COUNT(DISTINCT to_phone_e164)::INT
      FROM whatsapp_messages
     WHERE account_id = p_account_id
       AND accepted_at > NOW() - INTERVAL '24 hours';
$$;

-- Wakes the whatsapp-worker Edge Function when work is due. The URL and secret
-- live in Supabase Vault (never in this file); missing secrets = no-op.
CREATE OR REPLACE FUNCTION whatsapp_kick_worker()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_url TEXT;
    v_secret TEXT;
    v_apikey TEXT;
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM whatsapp_messages
         WHERE (status = 'queued' AND next_attempt_at <= NOW())
            OR (status = 'sending' AND locked_at < NOW() - INTERVAL '10 minutes')
    ) THEN
        RETURN;
    END IF;

    SELECT decrypted_secret INTO v_url
      FROM vault.decrypted_secrets WHERE name = 'whatsapp_worker_url';
    SELECT decrypted_secret INTO v_secret
      FROM vault.decrypted_secrets WHERE name = 'whatsapp_worker_secret';
    SELECT decrypted_secret INTO v_apikey
      FROM vault.decrypted_secrets WHERE name = 'whatsapp_worker_apikey';

    IF v_url IS NULL OR v_secret IS NULL OR v_apikey IS NULL THEN
        RETURN;
    END IF;

    PERFORM net.http_post(
        url := v_url,
        headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'apikey', v_apikey,
            'x-worker-secret', v_secret
        ),
        body := '{}'::jsonb,
        timeout_milliseconds := 60000
    );
END;
$$;

REVOKE ALL ON FUNCTION whatsapp_claim_messages(INT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION whatsapp_apply_status(UUID, TEXT, TEXT, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT, TEXT, BOOLEAN, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION whatsapp_reached_last_day(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION whatsapp_kick_worker() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION whatsapp_claim_messages(INT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION whatsapp_apply_status(UUID, TEXT, TEXT, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT, TEXT, BOOLEAN, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION whatsapp_reached_last_day(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION whatsapp_kick_worker() TO service_role;

-- cron.schedule upserts by job name, so re-running this file keeps ONE job.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        PERFORM cron.schedule('whatsapp-worker', '* * * * *', 'SELECT public.whatsapp_kick_worker()');
    END IF;
END $$;

-- =====================================================================
-- Migration 02: Nguoi dung, Phong, Pricing engine, Khach hang, CCCD
-- =====================================================================

-- =====================================================================
-- 2.1 NGUOI DUNG  (Part 4 — 1 Admin/Owner + 1-2 Staff)
-- =====================================================================
CREATE TABLE profiles (
  id                  UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username            TEXT NOT NULL UNIQUE,
  full_name           TEXT NOT NULL,
  phone               TEXT,
  role                user_role NOT NULL DEFAULT 'staff',
  -- Quyen mo rong cho staff (Part 4 dong 129 / V3 muc 7)
  can_view_identity   BOOLEAN NOT NULL DEFAULT false,
  can_export_identity BOOLEAN NOT NULL DEFAULT false,
  is_active           BOOLEAN NOT NULL DEFAULT true,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_profiles_touch BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- SECURITY DEFINER + search_path co dinh: tranh RLS de quy khi policy goi lai profiles
CREATE OR REPLACE FUNCTION app_role()
RETURNS user_role
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public, pg_temp AS $$
  SELECT role FROM profiles WHERE id = auth.uid() AND is_active;
$$;

CREATE OR REPLACE FUNCTION is_owner()
RETURNS BOOLEAN
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public, pg_temp AS $$
  SELECT COALESCE((SELECT role = 'owner' FROM profiles
                   WHERE id = auth.uid() AND is_active), false);
$$;

CREATE OR REPLACE FUNCTION is_staff_or_owner()
RETURNS BOOLEAN
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public, pg_temp AS $$
  SELECT EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND is_active);
$$;

CREATE OR REPLACE FUNCTION can_view_identity()
RETURNS BOOLEAN
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public, pg_temp AS $$
  SELECT COALESCE((SELECT role = 'owner' OR can_view_identity
                   FROM profiles WHERE id = auth.uid() AND is_active), false);
$$;

-- =====================================================================
-- 2.2 CAU HINH HE THONG (key-value)
-- =====================================================================
CREATE TABLE settings (
  key        TEXT PRIMARY KEY,
  value      JSONB NOT NULL,
  label      TEXT,
  updated_by UUID REFERENCES profiles(id),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION setting(p_key TEXT)
RETURNS JSONB
LANGUAGE sql SECURITY DEFINER STABLE
SET search_path = public, pg_temp AS $$
  SELECT value FROM settings WHERE key = p_key;
$$;

-- =====================================================================
-- 2.3 PHONG  (Module 02 — 16 phong, Admin sua duoc)
-- =====================================================================
CREATE TABLE rooms (
  id             BIGSERIAL PRIMARY KEY,
  code           TEXT NOT NULL UNIQUE,
  floor          SMALLINT NOT NULL,
  room_type      room_type NOT NULL,
  max_guests     SMALLINT NOT NULL DEFAULT 2 CHECK (max_guests > 0),
  status         room_status NOT NULL DEFAULT 'trong',
  needs_cleaning BOOLEAN NOT NULL DEFAULT false,
  note           TEXT,
  sort_order     SMALLINT NOT NULL DEFAULT 0,
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_rooms_status ON rooms (status) WHERE is_active;
CREATE TRIGGER trg_rooms_touch BEFORE UPDATE ON rooms
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 2.4 PRICING ENGINE  (Module 05 — module quan trong nhat)
--
-- Sua gia = TAO VERSION MOI, dong version cu bang effective_to.
-- Khong bao gio UPDATE gia cua version da dong
--   -> hoa don da chot vinh vien khong doi (dong 431-433).
-- =====================================================================
CREATE TABLE rate_plans (
  id             BIGSERIAL PRIMARY KEY,
  room_type      room_type   NOT NULL,
  rental_type    rental_type NOT NULL,
  version        INT         NOT NULL,
  config         JSONB       NOT NULL,
  effective_from TIMESTAMPTZ NOT NULL DEFAULT now(),
  effective_to   TIMESTAMPTZ,                       -- NULL = dang ap dung
  created_by     UUID REFERENCES profiles(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (room_type, rental_type, version),
  CHECK (effective_to IS NULL OR effective_to > effective_from)
);

-- Moi (room_type, rental_type) chi co DUNG MOT version dang mo
CREATE UNIQUE INDEX uq_rate_plan_current
  ON rate_plans (room_type, rental_type)
  WHERE effective_to IS NULL;

COMMENT ON COLUMN rate_plans.config IS
  'gio: {gia_gio_dau,gia_gio_tiep,so_gio_toi_thieu,buoc_tinh_phut,an_han_phut,phu_thu_qua_gio} | '
  'dem: {gia,gio_bat_dau,gio_ket_thuc,cho_tre_phut,phu_thu_tre_moi_gio,quy_tac_vuot} | '
  'ngay: {gia,cho_tre_phut,phi_tra_tre_moi_gio,chinh_sach_tra_som} (gio bat dau = gio nhan thuc te; gio ket thuc = nhan vien nhap = p_expected_out) | '
  'dai_ngay: {gia_moi_ngay,so_ngay_toi_thieu,bac_giam_gia[]} | '
  'thang: {gia,ky_thanh_toan,ngay_den_han,so_thang_coc,phi_tre_han_moi_ngay,chinh_sach_cham_dut_som,tu_dong_gia_han}';

-- Gia le / Tet — ghi de len rate_plans.config trong khoang ngay
CREATE TABLE price_overrides (
  id          BIGSERIAL PRIMARY KEY,
  label       TEXT NOT NULL,
  room_type   room_type,                 -- NULL = ap dung moi loai phong
  rental_type rental_type NOT NULL,
  from_date   DATE NOT NULL,
  to_date     DATE NOT NULL,
  config      JSONB NOT NULL,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_by  UUID REFERENCES profiles(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (to_date >= from_date)
);

CREATE INDEX idx_price_overrides_range
  ON price_overrides (rental_type, from_date, to_date) WHERE is_active;

-- Phu thu: khach them, dich vu le
CREATE TABLE surcharges (
  id         BIGSERIAL PRIMARY KEY,
  code       TEXT NOT NULL UNIQUE,
  name       TEXT NOT NULL,
  kind       TEXT NOT NULL CHECK (kind IN ('khach_them', 'dich_vu', 'khac')),
  unit_price BIGINT NOT NULL CHECK (unit_price >= 0),
  unit       TEXT NOT NULL DEFAULT 'lan' CHECK (unit IN ('lan','nguoi','dem','gio','ngay')),
  is_active  BOOLEAN NOT NULL DEFAULT true
);

-- =====================================================================
-- 2.5 KHACH HANG — tach 2 bang theo do nhay cam
--
-- customers          : staff doc thoai mai (ten, SDT) -> van hanh duoc
-- customer_identity  : CCCD / passport / ngay sinh / dia chi
--                      -> chi owner hoac staff co can_view_identity
-- (V3 muc 7: khong de lo so CCCD; dong 190: khong hien tren dashboard)
-- =====================================================================
CREATE TABLE customers (
  id           BIGSERIAL PRIMARY KEY,
  full_name    TEXT NOT NULL,
  phone        TEXT,
  is_blacklist BOOLEAN NOT NULL DEFAULT false,
  note         TEXT,
  created_by   UUID REFERENCES profiles(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_customers_phone ON customers (phone);
CREATE INDEX idx_customers_name_trgm ON customers USING gin (full_name gin_trgm_ops);
CREATE TRIGGER trg_customers_touch BEFORE UPDATE ON customers
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

CREATE TABLE customer_identity (
  customer_id     BIGINT PRIMARY KEY REFERENCES customers(id) ON DELETE CASCADE,
  guest_category  guest_category NOT NULL DEFAULT 'viet_nam',
  -- Cong dan Viet Nam
  cccd_number     TEXT,
  -- Nguoi nuoc ngoai (V3 dong 197-201: nhap tay, KHONG luu anh passport)
  passport_number TEXT,
  nationality     TEXT,
  visa_number     TEXT,
  visa_expiry     DATE,
  entry_date      DATE,
  entry_gate      TEXT,
  -- Chung
  dob             DATE,
  gender          TEXT CHECK (gender IN ('nam','nu','khac')),
  address         TEXT,          -- thuong tru, dung cho khai bao luu tru
  updated_by      UUID REFERENCES profiles(id),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Phan biet ro VN vs nuoc ngoai (V3 dong 201)
  CHECK (
    (guest_category = 'viet_nam'   AND passport_number IS NULL)
    OR
    (guest_category = 'nuoc_ngoai' AND cccd_number IS NULL AND nationality IS NOT NULL)
  )
);

CREATE INDEX idx_identity_cccd     ON customer_identity (cccd_number)     WHERE cccd_number IS NOT NULL;
CREATE INDEX idx_identity_passport ON customer_identity (passport_number) WHERE passport_number IS NOT NULL;
CREATE TRIGGER trg_identity_touch BEFORE UPDATE ON customer_identity
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 2.6 ANH CCCD  (V3 muc 4 — Supabase Private Storage, chi CCCD 2 mat)
-- DB chi luu PATH trong bucket private 'cccd'. Khong bao gio co URL public.
-- =====================================================================
CREATE TABLE customer_documents (
  id               BIGSERIAL PRIMARY KEY,
  customer_id      BIGINT NOT NULL UNIQUE REFERENCES customers(id) ON DELETE CASCADE,
  document_type    TEXT NOT NULL DEFAULT 'cccd',
  front_image_path TEXT,
  back_image_path  TEXT,
  uploaded_by      UUID REFERENCES profiles(id),
  uploaded_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  retention_status retention_status NOT NULL DEFAULT 'dang_luu',
  delete_after     DATE,
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- V3 dong 200/247: tuyet doi khong luu anh passport
  CONSTRAINT only_cccd_images CHECK (document_type = 'cccd')
);

CREATE INDEX idx_docs_retention ON customer_documents (delete_after)
  WHERE retention_status = 'dang_luu' AND delete_after IS NOT NULL;
CREATE TRIGGER trg_docs_touch BEFORE UPDATE ON customer_documents
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

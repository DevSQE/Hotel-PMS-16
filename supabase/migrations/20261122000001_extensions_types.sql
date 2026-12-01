-- =====================================================================
-- MINI HOTEL PMS 16 — Migration 01: Extensions, ENUM types, helpers
-- Master Prompt V3. Tien: BIGINT (dong). Thoi gian: TIMESTAMPTZ (UTC).
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS btree_gist;   -- EXCLUDE constraint chong trung phong
CREATE EXTENSION IF NOT EXISTS pg_trgm;      -- tim kiem ten khach khong dau chinh xac

-- ---------- Nguoi dung ----------
CREATE TYPE user_role AS ENUM ('owner', 'staff');

-- ---------- Phong ----------
CREATE TYPE room_type   AS ENUM ('don', 'doi');
CREATE TYPE room_status AS ENUM ('trong', 'dang_thue', 'da_dat', 'dang_ve_sinh', 'bao_tri');

-- ---------- Loai thue ----------
CREATE TYPE rental_type AS ENUM ('gio', 'dem', 'ngay', 'dai_ngay', 'thang');

-- ---------- Dat phong ----------
CREATE TYPE booking_status AS ENUM (
  'cho_xac_nhan',    -- Pending
  'da_xac_nhan',     -- Confirmed
  'da_nhan_phong',   -- Checked-in
  'hoan_thanh',      -- Completed
  'da_huy',          -- Cancelled
  'khong_den'        -- No-show
);

-- ---------- Hop dong thue thang ----------
CREATE TYPE contract_status AS ENUM ('hieu_luc', 'sap_het_han', 'het_han', 'da_cham_dut');

-- ---------- Tai chinh ----------
CREATE TYPE invoice_status AS ENUM ('nhap', 'da_chot', 'da_huy');
CREATE TYPE deposit_status AS ENUM ('dang_giu', 'da_tru', 'da_hoan', 'mat_coc');

-- ---------- Khach & khai bao luu tru (V3 muc 5) ----------
CREATE TYPE guest_category AS ENUM ('viet_nam', 'nuoc_ngoai');

CREATE TYPE declaration_type AS ENUM (
  'luu_tru',   -- cong dan Viet Nam: thong bao luu tru
  'tam_tru'    -- nguoi nuoc ngoai: khai bao tam tru
);

-- Luu y: "qua han" KHONG phai mot trang thai luu tru, no duoc suy ra tu
-- (declaration_status = 'chua_khai' AND declaration_deadline < now()).
CREATE TYPE declaration_status AS ENUM (
  'chua_khai',        -- do
  'cho_xac_nhan',     -- vang: da nhap tren cong nhung chua co ma xac nhan
  'da_xac_nhan',      -- xanh
  'khong_ap_dung'     -- xam: huy / khong can khai
);

-- ---------- Giay to ----------
CREATE TYPE retention_status AS ENUM ('dang_luu', 'het_han', 'da_xoa');

-- ---------- Mini-bar / nuoc uong ----------
CREATE TYPE inventory_kind AS ENUM (
  'nhap_kho',     -- + ton
  'ban',          -- - ton
  'tra_lai',      -- + ton
  'hong',         -- - ton
  'dieu_chinh'    -- +/- ton (kiem ke)
);

-- =====================================================================
-- Helper: gio Viet Nam
-- =====================================================================
CREATE OR REPLACE FUNCTION app_now_vn()
RETURNS TIMESTAMP
LANGUAGE sql STABLE AS $$
  SELECT (now() AT TIME ZONE 'Asia/Ho_Chi_Minh');
$$;

COMMENT ON FUNCTION app_now_vn IS 'Thoi diem hien tai theo gio Viet Nam (khong timezone), dung cho tinh han chot va bao cao theo ngay.';

-- =====================================================================
-- Helper: sinh ma tai lieu dang PREFIX-YYYY-00001
-- Dung mot sequence rieng cho tung loai, reset theo nam bang cach
-- nhung nam vao ma (sequence khong reset -> van duy nhat tuyet doi).
-- =====================================================================
CREATE SEQUENCE seq_booking_code;
CREATE SEQUENCE seq_invoice_code;
CREATE SEQUENCE seq_contract_code;
CREATE SEQUENCE seq_service_order_code;

CREATE OR REPLACE FUNCTION next_code(p_prefix TEXT, p_seq TEXT)
RETURNS TEXT
LANGUAGE plpgsql AS $$
DECLARE
  v_n BIGINT;
BEGIN
  EXECUTE format('SELECT nextval(%L)', p_seq) INTO v_n;
  RETURN p_prefix || '-' || to_char(app_now_vn(), 'YYYY') || '-'
         || lpad(v_n::TEXT, 5, '0');
END;
$$;

-- =====================================================================
-- Helper: trigger cap nhat updated_at
-- =====================================================================
CREATE OR REPLACE FUNCTION tg_touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

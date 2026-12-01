-- =====================================================================
-- Migration 04: Hoa don, Thanh toan, Tien coc, Chi phi
-- Nguyen tac: KHONG BAO GIO xoa cung du lieu tai chinh (dong 679-681).
-- =====================================================================

-- =====================================================================
-- 4.1 HOA DON  (Module 09)
-- =====================================================================
CREATE TABLE invoices (
  id              BIGSERIAL PRIMARY KEY,
  code            TEXT NOT NULL UNIQUE DEFAULT next_code('HD', 'seq_invoice_code'),
  -- 'phong'   : hoa don tien phong cua mot lan o / mot ky hop dong thang
  -- 'dich_vu' : hoa don ban do uong thanh toan ngay (khong gop vao tien phong)
  kind            TEXT NOT NULL DEFAULT 'phong' CHECK (kind IN ('phong','dich_vu')),
  stay_id         BIGINT REFERENCES stays(id),
  contract_id     BIGINT REFERENCES monthly_contracts(id),
  period          CHAR(7),                   -- 'YYYY-MM' cho hoa don thue thang
  customer_id     BIGINT NOT NULL REFERENCES customers(id),
  subtotal        BIGINT NOT NULL DEFAULT 0,
  discount        BIGINT NOT NULL DEFAULT 0 CHECK (discount >= 0),
  discount_reason TEXT,                      -- khong bat buoc; discount_by luon duoc ghi
  discount_by     UUID REFERENCES profiles(id),
  deposit_applied BIGINT NOT NULL DEFAULT 0 CHECK (deposit_applied >= 0),
  total           BIGINT NOT NULL DEFAULT 0,
  status          invoice_status NOT NULL DEFAULT 'nhap',
  issued_at       TIMESTAMPTZ,
  voided_at       TIMESTAMPTZ,
  voided_by       UUID REFERENCES profiles(id),
  void_reason     TEXT,
  rate_snapshot   JSONB,
  created_by      UUID REFERENCES profiles(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Giam gia phai ghi nguoi thuc hien (ly do khong bat buoc)
  CONSTRAINT discount_needs_actor
    CHECK (discount = 0 OR discount_by IS NOT NULL),
  -- Hoa don tien phong phai gan voi mot lan o HOAC mot ky hop dong thang.
  -- Hoa don dich vu (ban do uong tra ngay) co the dung doc lap.
  CONSTRAINT invoice_has_source
    CHECK (kind = 'dich_vu'
           OR stay_id IS NOT NULL
           OR (contract_id IS NOT NULL AND period IS NOT NULL)),
  CONSTRAINT void_needs_reason
    CHECK (status <> 'da_huy' OR (voided_at IS NOT NULL AND void_reason IS NOT NULL)),
  CONSTRAINT issued_when_closed
    CHECK (status <> 'da_chot' OR issued_at IS NOT NULL),
  CHECK (period IS NULL OR period ~ '^\d{4}-\d{2}$')
);

-- Moi lan o chi MOT hoa don tien phong hieu luc -> chong xuat hoa don trung.
-- Hoa don dich vu tra ngay khong bi rang buoc nay.
CREATE UNIQUE INDEX uq_invoice_room_per_stay ON invoices (stay_id)
  WHERE kind = 'phong' AND stay_id IS NOT NULL AND status <> 'da_huy';

-- Moi hop dong chi mot hoa don hieu luc / ky
CREATE UNIQUE INDEX uq_invoice_per_period ON invoices (contract_id, period)
  WHERE contract_id IS NOT NULL AND status <> 'da_huy';

CREATE INDEX idx_invoices_customer ON invoices (customer_id);
CREATE INDEX idx_invoices_kind     ON invoices (kind, issued_at DESC);
CREATE INDEX idx_invoices_issued   ON invoices (issued_at DESC) WHERE status = 'da_chot';
CREATE TRIGGER trg_invoices_touch BEFORE UPDATE ON invoices
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 4.2 DONG HOA DON
-- 'tien_phong' va 'do_uong' tach rieng de bao cao phan biet doanh thu
-- phong vs doanh thu dich vu (V3 dong 469).
-- =====================================================================
CREATE TABLE invoice_items (
  id          BIGSERIAL PRIMARY KEY,
  invoice_id  BIGINT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN (
                'tien_phong',      -- tien thue phong
                'qua_gio',         -- phu thu qua gio / tra tre
                'khach_them',      -- phu thu khach vuot
                'dien',            -- dien (hop dong thang)
                'nuoc_sinh_hoat',  -- nuoc sinh hoat (hop dong thang)
                'do_uong',         -- nuoc uong / mini-bar
                'dich_vu',         -- dich vu khac
                'phi_khac'         -- phi phat sinh
              )),
  description TEXT NOT NULL,
  quantity    NUMERIC(12,2) NOT NULL DEFAULT 1 CHECK (quantity > 0),
  unit        TEXT,
  unit_price  BIGINT NOT NULL,
  amount      BIGINT NOT NULL,
  ref_table   TEXT,      -- nguon goc, vd 'service_orders'
  ref_id      BIGINT,
  sort_order  SMALLINT NOT NULL DEFAULT 0
);

CREATE INDEX idx_invoice_items_invoice ON invoice_items (invoice_id);
CREATE INDEX idx_invoice_items_kind    ON invoice_items (kind);

-- =====================================================================
-- 4.3 TIEN COC — la NO PHAI TRA, khong phai doanh thu (dong 625-627)
-- Bao cao doanh thu LOAI TRU coc dang giu.
-- =====================================================================
CREATE TABLE deposits (
  id                 BIGSERIAL PRIMARY KEY,
  customer_id        BIGINT NOT NULL REFERENCES customers(id),
  booking_id         BIGINT REFERENCES bookings(id),
  contract_id        BIGINT REFERENCES monthly_contracts(id),
  amount             BIGINT NOT NULL CHECK (amount > 0),
  method             TEXT NOT NULL CHECK (method IN ('tien_mat','chuyen_khoan','qr','khac')),
  status             deposit_status NOT NULL DEFAULT 'dang_giu',
  taken_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
  applied_invoice_id BIGINT REFERENCES invoices(id),
  settled_at         TIMESTAMPTZ,
  handled_by         UUID REFERENCES profiles(id),
  note               TEXT,
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Da tat toan thi phai co thoi diem; da tru thi phai co hoa don
  CONSTRAINT settled_needs_time
    CHECK (status = 'dang_giu' OR settled_at IS NOT NULL),
  CONSTRAINT applied_needs_invoice
    CHECK (status <> 'da_tru' OR applied_invoice_id IS NOT NULL)
);

CREATE INDEX idx_deposits_holding  ON deposits (customer_id) WHERE status = 'dang_giu';
CREATE INDEX idx_deposits_booking  ON deposits (booking_id);
CREATE INDEX idx_deposits_contract ON deposits (contract_id);
CREATE TRIGGER trg_deposits_touch BEFORE UPDATE ON deposits
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 4.4 THANH TOAN
-- Khong sua, khong xoa. Sai thi tao BUT TOAN DAO (reverses_id).
-- QR chi la phuong tien: tien chi tinh la da thu khi nguoi co quyen
-- bam xac nhan (bank_confirmed) — dong 685.
-- =====================================================================
CREATE TABLE payments (
  id             BIGSERIAL PRIMARY KEY,
  invoice_id     BIGINT NOT NULL REFERENCES invoices(id),
  amount         BIGINT NOT NULL CHECK (amount <> 0),   -- am = hoan tien / dao
  method         TEXT NOT NULL CHECK (method IN ('tien_mat','chuyen_khoan','qr','khac')),
  bank_confirmed BOOLEAN NOT NULL DEFAULT false,
  confirmed_by   UUID REFERENCES profiles(id),
  confirmed_at   TIMESTAMPTZ,
  paid_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  reverses_id    BIGINT REFERENCES payments(id),
  received_by    UUID REFERENCES profiles(id),
  note           TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Chuyen khoan / QR phai duoc xac nhan thu cong moi tinh la da thu
  CONSTRAINT transfer_needs_confirm CHECK (
    method = 'tien_mat' OR method = 'khac'
    OR bank_confirmed = false
    OR (confirmed_by IS NOT NULL AND confirmed_at IS NOT NULL)
  ),
  -- But toan dao phai nguoc dau va chi dao mot lan
  CONSTRAINT reversal_has_note CHECK (reverses_id IS NULL OR note IS NOT NULL)
);

CREATE INDEX idx_payments_invoice ON payments (invoice_id);
CREATE INDEX idx_payments_paid_at ON payments (paid_at DESC);
CREATE UNIQUE INDEX uq_payment_reversed_once ON payments (reverses_id)
  WHERE reverses_id IS NOT NULL;

-- Chan UPDATE/DELETE tren payments o tang database
CREATE OR REPLACE FUNCTION tg_payments_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Khong duoc xoa thanh toan. Hay tao but toan dao (reverses_id).';
  END IF;
  -- Chi cho phep cap nhat truong xac nhan chuyen khoan
  IF NEW.invoice_id IS DISTINCT FROM OLD.invoice_id
     OR NEW.amount   IS DISTINCT FROM OLD.amount
     OR NEW.method   IS DISTINCT FROM OLD.method
     OR NEW.paid_at  IS DISTINCT FROM OLD.paid_at
     OR NEW.reverses_id IS DISTINCT FROM OLD.reverses_id THEN
    RAISE EXCEPTION 'Khong duoc sua thanh toan da ghi. Hay tao but toan dao.';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_payments_no_delete BEFORE DELETE ON payments
  FOR EACH ROW EXECUTE FUNCTION tg_payments_immutable();
CREATE TRIGGER trg_payments_no_update BEFORE UPDATE ON payments
  FOR EACH ROW EXECUTE FUNCTION tg_payments_immutable();

-- Chan xoa hoa don da chot
CREATE OR REPLACE FUNCTION tg_invoice_no_delete()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'da_chot' THEN
    RAISE EXCEPTION 'Khong duoc xoa hoa don da chot. Hay huy hoa don (status = da_huy).';
  END IF;
  RETURN OLD;
END;
$$;

CREATE TRIGGER trg_invoices_no_delete BEFORE DELETE ON invoices
  FOR EACH ROW EXECUTE FUNCTION tg_invoice_no_delete();

-- =====================================================================
-- 4.5 CHI PHI  (Module 08B)
-- =====================================================================
CREATE TABLE expenses (
  id              BIGSERIAL PRIMARY KEY,
  spend_date      DATE NOT NULL,
  category        TEXT NOT NULL CHECK (category IN (
                    'dien','nuoc','internet','luong','ve_sinh','giat_ui',
                    'bao_tri','vat_tu','sua_chua','thue_phi','nhap_do_uong','khac'
                  )),
  description     TEXT NOT NULL,
  amount          BIGINT NOT NULL CHECK (amount > 0),
  method          TEXT NOT NULL DEFAULT 'tien_mat'
                    CHECK (method IN ('tien_mat','chuyen_khoan','qr','khac')),
  paid_by         TEXT,                  -- ai ung tien
  receipt_path    TEXT,                  -- anh chung tu (bucket private 'chungtu')
  note            TEXT,
  created_by      UUID REFERENCES profiles(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_expenses_date     ON expenses (spend_date DESC);
CREATE INDEX idx_expenses_category ON expenses (category, spend_date);
CREATE TRIGGER trg_expenses_touch BEFORE UPDATE ON expenses
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

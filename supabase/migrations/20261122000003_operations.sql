-- =====================================================================
-- Migration 03: Dat phong, Luu tru, Khai bao Cong an, Thue thang
-- =====================================================================

-- =====================================================================
-- 3.1 DAT PHONG  (Module 03)
-- =====================================================================
CREATE TABLE bookings (
  id             BIGSERIAL PRIMARY KEY,
  code           TEXT NOT NULL UNIQUE DEFAULT next_code('DP', 'seq_booking_code'),
  room_id        BIGINT NOT NULL REFERENCES rooms(id),
  customer_id    BIGINT NOT NULL REFERENCES customers(id),
  contract_id    BIGINT,                      -- FK them sau (3.5) de tranh vong lap
  rental_type    rental_type NOT NULL,
  expected_in    TIMESTAMPTZ NOT NULL,
  expected_out   TIMESTAMPTZ NOT NULL,
  guest_count    SMALLINT NOT NULL DEFAULT 1 CHECK (guest_count > 0),
  status         booking_status NOT NULL DEFAULT 'cho_xac_nhan',
  source         TEXT CHECK (source IN ('truc_tiep','dien_thoai','zalo','khac')),
  deposit_amount BIGINT NOT NULL DEFAULT 0 CHECK (deposit_amount >= 0),
  -- Dong bang gia khi xac nhan (dong 432)
  rate_plan_id   BIGINT REFERENCES rate_plans(id),
  rate_snapshot  JSONB,
  expected_total BIGINT NOT NULL DEFAULT 0,
  note           TEXT,
  created_by     UUID REFERENCES profiles(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (expected_out > expected_in)
);

-- *** KHOA TRUNG PHONG O TANG DATABASE (dong 285) ***
-- Booking da huy / khong den KHONG chan phong (dong 287).
-- Hop dong thue thang cung sinh mot booking -> dung chung dung rang buoc nay,
-- nen phong dang co hop dong thang tu dong khong ai dat duoc (dong 542). DRY.
ALTER TABLE bookings ADD CONSTRAINT bookings_no_overlap
  EXCLUDE USING gist (
    room_id WITH =,
    tstzrange(expected_in, expected_out, '[)') WITH &&
  ) WHERE (status IN ('cho_xac_nhan', 'da_xac_nhan', 'da_nhan_phong'));

CREATE INDEX idx_bookings_room_time ON bookings (room_id, expected_in, expected_out);
CREATE INDEX idx_bookings_status    ON bookings (status, expected_in);
CREATE INDEX idx_bookings_customer  ON bookings (customer_id);
CREATE TRIGGER trg_bookings_touch BEFORE UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 3.2 LAN O THUC TE  (Module 04)
-- =====================================================================
CREATE TABLE stays (
  id             BIGSERIAL PRIMARY KEY,
  booking_id     BIGINT REFERENCES bookings(id),
  room_id        BIGINT NOT NULL REFERENCES rooms(id),
  customer_id    BIGINT NOT NULL REFERENCES customers(id),  -- khach dung ten
  rental_type    rental_type NOT NULL,
  actual_in      TIMESTAMPTZ NOT NULL DEFAULT now(),
  expected_out   TIMESTAMPTZ NOT NULL,
  actual_out     TIMESTAMPTZ,
  guest_count    SMALLINT NOT NULL DEFAULT 1 CHECK (guest_count > 0),
  vehicle_plate  TEXT,
  -- Gia dong bang luc check-in: doi gia ve sau khong anh huong (dong 433)
  rate_plan_id   BIGINT NOT NULL REFERENCES rate_plans(id),
  rate_snapshot  JSONB NOT NULL,
  note           TEXT,
  checked_in_by  UUID REFERENCES profiles(id),
  checked_out_by UUID REFERENCES profiles(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (actual_out IS NULL OR actual_out >= actual_in)
);

-- Moi phong chi co DUNG MOT lan o dang mo -> chong check-in/check-out trung (dong 351)
CREATE UNIQUE INDEX uq_stay_open_per_room ON stays (room_id) WHERE actual_out IS NULL;
CREATE INDEX idx_stays_customer ON stays (customer_id);
CREATE INDEX idx_stays_in       ON stays (actual_in DESC);
CREATE TRIGGER trg_stays_touch BEFORE UPDATE ON stays
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 3.3 NGUOI O TRONG PHONG  (V3 muc 5E + bang stay_occupants)
-- "Khong duoc gia dinh nguoi dat phong la nguoi duy nhat o" (dong 342)
-- =====================================================================
CREATE TABLE stay_occupants (
  id               BIGSERIAL PRIMARY KEY,
  stay_id          BIGINT NOT NULL REFERENCES stays(id) ON DELETE CASCADE,
  customer_id      BIGINT NOT NULL REFERENCES customers(id),
  guest_type       guest_category NOT NULL DEFAULT 'viet_nam',
  is_primary_guest BOOLEAN NOT NULL DEFAULT false,
  checkin_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  checkout_at      TIMESTAMPTZ,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (stay_id, customer_id),
  CHECK (checkout_at IS NULL OR checkout_at >= checkin_at)
);

-- Dung mot khach chinh moi lan o
CREATE UNIQUE INDEX uq_primary_occupant ON stay_occupants (stay_id) WHERE is_primary_guest;
CREATE INDEX idx_occupants_customer ON stay_occupants (customer_id);

-- =====================================================================
-- 3.4 KHAI BAO LUU TRU / TAM TRU CONG AN  (V3 muc 5 — module moi)
--
-- Ung dung KHONG tu gui len cong Cong an (dong 218-220).
-- Ung dung chuan bi du lieu, theo doi han chot, luu ma xac nhan.
-- Cong chinh thuc: https://tbltkbtt.bocongan.gov.vn/
-- =====================================================================
CREATE TABLE residence_declarations (
  id                        BIGSERIAL PRIMARY KEY,
  stay_id                   BIGINT NOT NULL REFERENCES stays(id) ON DELETE CASCADE,
  occupant_id               BIGINT NOT NULL UNIQUE
                              REFERENCES stay_occupants(id) ON DELETE CASCADE,
  guest_category            guest_category NOT NULL,
  declaration_type          declaration_type NOT NULL,
  declaration_status        declaration_status NOT NULL DEFAULT 'chua_khai',
  declaration_deadline      TIMESTAMPTZ NOT NULL,
  submitted_at              TIMESTAMPTZ,
  responsible_user_id       UUID REFERENCES profiles(id),
  official_reference_number TEXT,          -- ma xac nhan tu cong Cong an
  evidence_path             TEXT,          -- anh chup xac nhan (bucket private)
  notes                     TEXT,
  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- VN -> thong bao luu tru; nuoc ngoai -> khai bao tam tru
  CHECK (
    (guest_category = 'viet_nam'   AND declaration_type = 'luu_tru')
    OR
    (guest_category = 'nuoc_ngoai' AND declaration_type = 'tam_tru')
  ),
  -- Da xac nhan thi phai co thoi diem gui
  CHECK (declaration_status <> 'da_xac_nhan' OR submitted_at IS NOT NULL)
);

CREATE INDEX idx_decl_pending ON residence_declarations (declaration_deadline)
  WHERE declaration_status = 'chua_khai';
CREATE INDEX idx_decl_stay ON residence_declarations (stay_id);
CREATE TRIGGER trg_decl_touch BEFORE UPDATE ON residence_declarations
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

COMMENT ON TABLE residence_declarations IS
  'Theo doi khai bao luu tru. Ung dung KHONG gui du lieu len cong Cong an; '
  'nhan vien tu nhap tren https://tbltkbtt.bocongan.gov.vn/ roi cap nhat lai o day.';

-- =====================================================================
-- 3.5 HOP DONG THUE THANG  (Module 07)
-- =====================================================================
CREATE TABLE monthly_contracts (
  id             BIGSERIAL PRIMARY KEY,
  code           TEXT NOT NULL UNIQUE DEFAULT next_code('HDT', 'seq_contract_code'),
  room_id        BIGINT NOT NULL REFERENCES rooms(id),
  customer_id    BIGINT NOT NULL REFERENCES customers(id),
  booking_id     BIGINT REFERENCES bookings(id),   -- booking chan phong ca ky han
  start_date     DATE NOT NULL,
  end_date       DATE NOT NULL,
  rent_amount    BIGINT NOT NULL CHECK (rent_amount >= 0),
  deposit_amount BIGINT NOT NULL DEFAULT 0 CHECK (deposit_amount >= 0),
  due_day        SMALLINT NOT NULL DEFAULT 5 CHECK (due_day BETWEEN 1 AND 28),
  pay_frequency  TEXT NOT NULL DEFAULT 'thang' CHECK (pay_frequency IN ('thang','quy')),
  -- Dien nuoc
  electric_rate  BIGINT NOT NULL DEFAULT 0 CHECK (electric_rate >= 0),
  water_rate     BIGINT NOT NULL DEFAULT 0 CHECK (water_rate >= 0),
  water_mode     TEXT NOT NULL DEFAULT 'khoi' CHECK (water_mode IN ('khoi','nguoi')),
  other_fee      BIGINT NOT NULL DEFAULT 0 CHECK (other_fee >= 0),
  -- Khong bao gio tu dong gia han ma khong co nguoi duyet (dong 538)
  auto_renew     BOOLEAN NOT NULL DEFAULT false,
  status         contract_status NOT NULL DEFAULT 'hieu_luc',
  note           TEXT,
  rate_snapshot  JSONB NOT NULL,
  created_by     UUID REFERENCES profiles(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (end_date > start_date)
);

CREATE INDEX idx_contracts_status ON monthly_contracts (status, end_date);
CREATE INDEX idx_contracts_room   ON monthly_contracts (room_id);
CREATE TRIGGER trg_contracts_touch BEFORE UPDATE ON monthly_contracts
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

ALTER TABLE bookings
  ADD CONSTRAINT bookings_contract_fk
  FOREIGN KEY (contract_id) REFERENCES monthly_contracts(id) ON DELETE SET NULL;

-- Chi so dien nuoc theo ky
CREATE TABLE meter_readings (
  id           BIGSERIAL PRIMARY KEY,
  contract_id  BIGINT NOT NULL REFERENCES monthly_contracts(id) ON DELETE CASCADE,
  period       CHAR(7) NOT NULL,              -- 'YYYY-MM'
  electric_old INT NOT NULL CHECK (electric_old >= 0),
  electric_new INT NOT NULL CHECK (electric_new >= 0),
  water_old    INT NOT NULL DEFAULT 0 CHECK (water_old >= 0),
  water_new    INT NOT NULL DEFAULT 0 CHECK (water_new >= 0),
  person_count SMALLINT NOT NULL DEFAULT 1 CHECK (person_count > 0),
  recorded_by  UUID REFERENCES profiles(id),
  recorded_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (contract_id, period),
  CHECK (electric_new >= electric_old),
  CHECK (water_new >= water_old),
  CHECK (period ~ '^\d{4}-\d{2}$')
);

-- =====================================================================
-- 3.6 DOI PHONG  (Module 02 — "Change room")
-- =====================================================================
CREATE TABLE stay_room_moves (
  id           BIGSERIAL PRIMARY KEY,
  stay_id      BIGINT NOT NULL REFERENCES stays(id) ON DELETE CASCADE,
  from_room_id BIGINT NOT NULL REFERENCES rooms(id),
  to_room_id   BIGINT NOT NULL REFERENCES rooms(id),
  moved_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  reason       TEXT,
  moved_by     UUID REFERENCES profiles(id),
  CHECK (from_room_id <> to_room_id)
);

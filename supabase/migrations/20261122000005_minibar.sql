-- =====================================================================
-- Migration 05: NUOC UONG & MINI-BAR  (V3 module moi)
-- Tru ton kho trong transaction, dong bang gia ban lich su,
-- tach doanh thu do uong khoi doanh thu phong.
-- =====================================================================

-- =====================================================================
-- 5.1 SAN PHAM
-- =====================================================================
CREATE TABLE products (
  id             BIGSERIAL PRIMARY KEY,
  sku            TEXT UNIQUE,
  name           TEXT NOT NULL,
  category       TEXT NOT NULL CHECK (category IN (
                   'nuoc_suoi','nuoc_ngot','tang_luc','bia','tra','ca_phe','mi_snack','khac'
                 )),
  unit           TEXT NOT NULL DEFAULT 'chai'
                   CHECK (unit IN ('chai','lon','hop','goi','ly','cai')),
  purchase_price BIGINT NOT NULL DEFAULT 0 CHECK (purchase_price >= 0),
  selling_price  BIGINT NOT NULL DEFAULT 0 CHECK (selling_price >= 0),
  barcode        TEXT,
  min_stock      INT NOT NULL DEFAULT 0 CHECK (min_stock >= 0),
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_by     UUID REFERENCES profiles(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_products_active   ON products (category) WHERE is_active;
CREATE INDEX idx_products_barcode  ON products (barcode) WHERE barcode IS NOT NULL;
CREATE TRIGGER trg_products_touch BEFORE UPDATE ON products
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 5.2 TON KHO (1 dong / san pham)
-- =====================================================================
CREATE TABLE product_inventory (
  product_id BIGINT PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
  quantity   INT NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Tao dong ton kho ngay khi them san pham
CREATE OR REPLACE FUNCTION tg_product_init_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO product_inventory (product_id, quantity)
  VALUES (NEW.id, 0)
  ON CONFLICT (product_id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_products_init_inv AFTER INSERT ON products
  FOR EACH ROW EXECUTE FUNCTION tg_product_init_inventory();

-- =====================================================================
-- 5.3 DON DICH VU PHONG
-- =====================================================================
CREATE TABLE service_orders (
  id           BIGSERIAL PRIMARY KEY,
  code         TEXT NOT NULL UNIQUE DEFAULT next_code('DV', 'seq_service_order_code'),
  room_id      BIGINT NOT NULL REFERENCES rooms(id),
  stay_id      BIGINT REFERENCES stays(id),
  invoice_id   BIGINT REFERENCES invoices(id),     -- khi ghi vao hoa don phong
  settlement   TEXT NOT NULL DEFAULT 'ghi_vao_hoa_don'
                 CHECK (settlement IN ('tra_ngay','ghi_vao_hoa_don')),
  total        BIGINT NOT NULL DEFAULT 0 CHECK (total >= 0),
  status       TEXT NOT NULL DEFAULT 'mo'
                 CHECK (status IN ('mo','da_xac_nhan','da_huy')),
  confirmed_at TIMESTAMPTZ,
  confirmed_by UUID REFERENCES profiles(id),
  cancelled_at TIMESTAMPTZ,
  cancelled_by UUID REFERENCES profiles(id),
  note         TEXT,
  created_by   UUID REFERENCES profiles(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Ghi vao hoa don phong thi BUOC phai co lan o
  CONSTRAINT bill_to_room_needs_stay
    CHECK (settlement = 'tra_ngay' OR stay_id IS NOT NULL),
  CONSTRAINT confirmed_needs_time
    CHECK (status <> 'da_xac_nhan' OR confirmed_at IS NOT NULL)
);

CREATE INDEX idx_service_orders_stay   ON service_orders (stay_id);
CREATE INDEX idx_service_orders_room   ON service_orders (room_id, created_at DESC);
CREATE INDEX idx_service_orders_status ON service_orders (status);
CREATE TRIGGER trg_service_orders_touch BEFORE UPDATE ON service_orders
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- Chong gan sai phong / lan o (dong 455)
CREATE OR REPLACE FUNCTION tg_service_order_validate()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
  v_room BIGINT;
  v_out  TIMESTAMPTZ;
BEGIN
  IF NEW.stay_id IS NOT NULL THEN
    SELECT room_id, actual_out INTO v_room, v_out FROM stays WHERE id = NEW.stay_id;
    IF v_room IS NULL THEN
      RAISE EXCEPTION 'Lan o khong ton tai (stay_id = %).', NEW.stay_id;
    END IF;
    IF v_room <> NEW.room_id THEN
      RAISE EXCEPTION 'Lan o % thuoc phong khac, khong phai phong %.', NEW.stay_id, NEW.room_id;
    END IF;
    IF v_out IS NOT NULL AND NEW.status = 'mo' THEN
      RAISE EXCEPTION 'Khach da tra phong, khong the mo don dich vu moi cho lan o nay.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_service_order_validate
  BEFORE INSERT OR UPDATE ON service_orders
  FOR EACH ROW EXECUTE FUNCTION tg_service_order_validate();

-- =====================================================================
-- 5.4 DONG DON DICH VU — dong bang gia ban VA gia nhap (dong 470)
-- =====================================================================
CREATE TABLE service_order_items (
  id               BIGSERIAL PRIMARY KEY,
  service_order_id BIGINT NOT NULL REFERENCES service_orders(id) ON DELETE CASCADE,
  product_id       BIGINT NOT NULL REFERENCES products(id),
  quantity         INT NOT NULL CHECK (quantity > 0),
  unit_price       BIGINT NOT NULL CHECK (unit_price >= 0),   -- gia ban luc ban
  unit_cost        BIGINT NOT NULL DEFAULT 0 CHECK (unit_cost >= 0), -- gia nhap luc ban
  amount           BIGINT NOT NULL CHECK (amount >= 0),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_soi_order   ON service_order_items (service_order_id);
CREATE INDEX idx_soi_product ON service_order_items (product_id);

-- =====================================================================
-- 5.5 SO NHAT KY KHO
-- quantity: duong = tang ton, am = giam ton
-- =====================================================================
CREATE TABLE inventory_transactions (
  id                    BIGSERIAL PRIMARY KEY,
  product_id            BIGINT NOT NULL REFERENCES products(id),
  kind                  inventory_kind NOT NULL,
  quantity              INT NOT NULL CHECK (quantity <> 0),
  unit_cost             BIGINT,          -- gia nhap (khi kind = nhap_kho)
  service_order_item_id BIGINT REFERENCES service_order_items(id) ON DELETE SET NULL,
  reverses_id           BIGINT REFERENCES inventory_transactions(id),
  note                  TEXT,
  created_by            UUID REFERENCES profiles(id),
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Dau cua so luong phai khop loai giao dich
  CONSTRAINT qty_sign_matches_kind CHECK (
    (kind IN ('nhap_kho','tra_lai') AND quantity > 0)
    OR (kind IN ('ban','hong')      AND quantity < 0)
    OR  kind = 'dieu_chinh'
  )
);

CREATE INDEX idx_inv_tx_product ON inventory_transactions (product_id, created_at DESC);
CREATE INDEX idx_inv_tx_kind    ON inventory_transactions (kind, created_at DESC);
CREATE INDEX idx_inv_tx_soi     ON inventory_transactions (service_order_item_id);

-- So nhat ky kho la append-only
CREATE OR REPLACE FUNCTION tg_inv_tx_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'So nhat ky kho khong duoc sua/xoa. Hay ghi giao dich dieu chinh moi.';
END;
$$;

CREATE TRIGGER trg_inv_tx_no_update BEFORE UPDATE ON inventory_transactions
  FOR EACH ROW EXECUTE FUNCTION tg_inv_tx_immutable();
CREATE TRIGGER trg_inv_tx_no_delete BEFORE DELETE ON inventory_transactions
  FOR EACH ROW EXECUTE FUNCTION tg_inv_tx_immutable();

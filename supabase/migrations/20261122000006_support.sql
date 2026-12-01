-- =====================================================================
-- Migration 06: Mau tin Zalo, Nhat ky chia se, Backup, Audit log
-- =====================================================================

-- =====================================================================
-- 6.1 MAU TIN NHAN  (V3 muc 3 — CHIA SE QUA ZALO CA NHAN, khong co OA)
-- Ung dung KHONG tu gui tin. Chi soan noi dung + copy / Web Share / mo Zalo.
-- KHONG luu mat khau hay token Zalo (dong 156).
-- =====================================================================
CREATE TABLE message_templates (
  id               BIGSERIAL PRIMARY KEY,
  template_name    TEXT NOT NULL,
  message_type     TEXT NOT NULL UNIQUE CHECK (message_type IN (
                     'xac_nhan_dat_phong',    -- 1. Booking confirmation
                     'nhac_dat_phong',        -- 2. Booking reminder
                     'xac_nhan_nhan_phong',   -- 3. Check-in confirmation
                     'nhac_tra_phong',        -- 4. Checkout reminder
                     'nhac_tien_thue_thang',  -- 5. Monthly rental payment reminder
                     'nhac_qua_han',          -- 6. Overdue payment reminder
                     'nhac_het_han_hop_dong'  -- 7. Contract expiration reminder
                   )),
  template_content TEXT NOT NULL,
  is_active        BOOLEAN NOT NULL DEFAULT true,
  updated_by       UUID REFERENCES profiles(id),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON COLUMN message_templates.template_content IS
  'Bien thay the: {ten_khach} {so_phong} {ngay_nhan} {gio_nhan} {ngay_tra} {gio_tra} '
  '{so_tien} {tien_coc} {con_lai} {ky} {ngay_den_han} {ngay_het_han} {ten_nha_nghi} {sdt_nha_nghi}. '
  'TUYET DOI khong dua anh CCCD hay so giay to day du vao mau tin (V3 dong 519).';

CREATE TRIGGER trg_msg_templates_touch BEFORE UPDATE ON message_templates
  FOR EACH ROW EXECUTE FUNCTION tg_touch_updated_at();

-- =====================================================================
-- 6.2 NHAT KY CHIA SE TIN NHAN
-- Chi ghi nhan "da soan" va "nguoi dung tu danh dau da gui".
-- KHONG BAO GIO khang dinh Zalo da gui thanh cong (dong 153-155).
-- =====================================================================
CREATE TABLE message_share_logs (
  id                      BIGSERIAL PRIMARY KEY,
  customer_id             BIGINT REFERENCES customers(id) ON DELETE SET NULL,
  stay_id                 BIGINT REFERENCES stays(id) ON DELETE SET NULL,
  contract_id             BIGINT REFERENCES monthly_contracts(id) ON DELETE SET NULL,
  invoice_id              BIGINT REFERENCES invoices(id) ON DELETE SET NULL,
  message_type            TEXT NOT NULL,
  channel                 TEXT NOT NULL CHECK (channel IN (
                            'copy',              -- nut Copy Message
                            'chia_se_thiet_bi',  -- Web Share API cua dien thoai
                            'mo_zalo'            -- mo zalo.me, nguoi dung tu gui
                          )),
  rendered_body           TEXT NOT NULL,
  prepared_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  manually_marked_sent_at TIMESTAMPTZ,       -- nguoi dung tu bam "da gui"
  status                  TEXT NOT NULL DEFAULT 'da_soan' CHECK (status IN (
                            'da_soan',            -- chi moi soan noi dung
                            'danh_dau_da_gui',    -- nhan vien tu danh dau
                            'da_bo'
                          )),
  -- Chong soan trung cung mot thong bao cho cung mot doi tuong
  dedupe_key              TEXT UNIQUE,
  created_by              UUID REFERENCES profiles(id),
  CONSTRAINT marked_needs_time
    CHECK (status <> 'danh_dau_da_gui' OR manually_marked_sent_at IS NOT NULL)
);

CREATE INDEX idx_share_logs_customer ON message_share_logs (customer_id, prepared_at DESC);
CREATE INDEX idx_share_logs_type     ON message_share_logs (message_type, prepared_at DESC);

-- =====================================================================
-- 6.3 NHAT KY BACKUP  (V3 muc 2)
-- Supabase Free KHONG co backup tu dong. Ung dung chi xuat tay + nhac lich.
-- KHONG duoc hien thi la "da backup tu dong" (dong 85).
-- =====================================================================
CREATE TABLE backup_logs (
  id               BIGSERIAL PRIMARY KEY,
  backup_type      TEXT NOT NULL CHECK (backup_type IN (
                     'xuat_thu_cong',      -- Admin bam nut xuat
                     'kiem_tra_phuc_hoi'   -- Test restore (dong 84)
                   )),
  backup_date      TIMESTAMPTZ NOT NULL DEFAULT now(),
  backup_status    TEXT NOT NULL CHECK (backup_status IN ('thanh_cong','that_bai')),
  storage_location TEXT,          -- 'tai_ve_may','google_drive','usb', ...
  is_encrypted     BOOLEAN NOT NULL DEFAULT false,
  row_counts       JSONB,         -- so dong tung bang, de doi chieu khi phuc hoi
  file_size_bytes  BIGINT,
  created_by       UUID REFERENCES profiles(id),
  notes            TEXT
);

CREATE INDEX idx_backup_logs_date ON backup_logs (backup_date DESC);

-- =====================================================================
-- 6.4 AUDIT LOG  (append-only)
-- Moi thao tac quan trong phai ghi nguoi thuc hien (dong 132).
-- =====================================================================
CREATE TABLE audit_log (
  id         BIGSERIAL PRIMARY KEY,
  user_id    UUID REFERENCES profiles(id),
  action     TEXT NOT NULL,
  entity     TEXT NOT NULL,
  entity_id  BIGINT,
  detail     JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_audit_created ON audit_log (created_at DESC);
CREATE INDEX idx_audit_entity  ON audit_log (entity, entity_id);
CREATE INDEX idx_audit_user    ON audit_log (user_id, created_at DESC);
CREATE INDEX idx_audit_action  ON audit_log (action, created_at DESC);

COMMENT ON TABLE audit_log IS
  'Cac action chuan: booking.create/update/cancel, stay.checkin/checkout/move_room, '
  'invoice.create/close/void, payment.create/reverse, deposit.settle, '
  'price.update, identity.view, document.view/download/delete, '
  'declaration.update, inventory.adjust, service_order.confirm/cancel, '
  'profile.create/update, settings.update, backup.export.';

CREATE OR REPLACE FUNCTION tg_audit_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Audit log chi duoc ghi them, khong duoc sua hay xoa.';
END;
$$;

CREATE TRIGGER trg_audit_no_update BEFORE UPDATE ON audit_log
  FOR EACH ROW EXECUTE FUNCTION tg_audit_immutable();
CREATE TRIGGER trg_audit_no_delete BEFORE DELETE ON audit_log
  FOR EACH ROW EXECUTE FUNCTION tg_audit_immutable();

-- Ham ghi audit dung trong moi RPC
CREATE OR REPLACE FUNCTION audit(
  p_action TEXT, p_entity TEXT, p_entity_id BIGINT, p_detail JSONB DEFAULT NULL
) RETURNS VOID
LANGUAGE sql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
  INSERT INTO audit_log (user_id, action, entity, entity_id, detail)
  VALUES (auth.uid(), p_action, p_entity, p_entity_id, p_detail);
$$;

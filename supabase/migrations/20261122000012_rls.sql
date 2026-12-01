-- =====================================================================
-- Migration 12: ROW LEVEL SECURITY + phan quyen + bao cao gioi han
--
-- Nguyen tac:
--   * Moi bang BAT RLS. Mac dinh khong cho gi.
--   * Thao tac tien bac chi di qua RPC (SECURITY DEFINER) -> kiem tra
--     quyen o server, khong tin client (dong 73).
--   * Bang nhay cam (CCCD) chi mo cho chu hoac staff duoc cap quyen.
--   * Bao cao doanh thu / lai lo: CHI CHU (Part 4 dong 126-127).
-- =====================================================================

ALTER TABLE profiles               ENABLE ROW LEVEL SECURITY;
ALTER TABLE settings               ENABLE ROW LEVEL SECURITY;
ALTER TABLE rooms                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE rate_plans             ENABLE ROW LEVEL SECURITY;
ALTER TABLE price_overrides        ENABLE ROW LEVEL SECURITY;
ALTER TABLE surcharges             ENABLE ROW LEVEL SECURITY;
ALTER TABLE customers              ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_identity      ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_documents     ENABLE ROW LEVEL SECURITY;
ALTER TABLE bookings               ENABLE ROW LEVEL SECURITY;
ALTER TABLE stays                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE stay_occupants         ENABLE ROW LEVEL SECURITY;
ALTER TABLE stay_room_moves        ENABLE ROW LEVEL SECURITY;
ALTER TABLE residence_declarations ENABLE ROW LEVEL SECURITY;
ALTER TABLE monthly_contracts      ENABLE ROW LEVEL SECURITY;
ALTER TABLE meter_readings         ENABLE ROW LEVEL SECURITY;
ALTER TABLE invoices               ENABLE ROW LEVEL SECURITY;
ALTER TABLE invoice_items          ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments               ENABLE ROW LEVEL SECURITY;
ALTER TABLE deposits               ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses               ENABLE ROW LEVEL SECURITY;
ALTER TABLE products               ENABLE ROW LEVEL SECURITY;
ALTER TABLE product_inventory      ENABLE ROW LEVEL SECURITY;
ALTER TABLE inventory_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE service_orders         ENABLE ROW LEVEL SECURITY;
ALTER TABLE service_order_items    ENABLE ROW LEVEL SECURITY;
ALTER TABLE message_templates      ENABLE ROW LEVEL SECURITY;
ALTER TABLE message_share_logs     ENABLE ROW LEVEL SECURITY;
ALTER TABLE backup_logs            ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_log              ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------
-- 12.1 Nguoi dung
-- ---------------------------------------------------------------------
CREATE POLICY p_profiles_select ON profiles FOR SELECT TO authenticated
  USING (id = auth.uid() OR is_owner());
CREATE POLICY p_profiles_self_update ON profiles FOR UPDATE TO authenticated
  USING (id = auth.uid()) WITH CHECK (id = auth.uid() AND role = app_role());
CREATE POLICY p_profiles_owner_all ON profiles FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

-- ---------------------------------------------------------------------
-- 12.2 Cau hinh — key bat dau bang 'secret_' chi chu doc duoc
-- ---------------------------------------------------------------------
CREATE POLICY p_settings_select ON settings FOR SELECT TO authenticated
  USING (is_owner() OR key NOT LIKE 'secret\_%');
CREATE POLICY p_settings_owner_write ON settings FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

-- ---------------------------------------------------------------------
-- 12.3 Phong — nhan vien doi trang thai qua RPC fn_set_room_status()
-- ---------------------------------------------------------------------
CREATE POLICY p_rooms_select ON rooms FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_rooms_owner_write ON rooms FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

-- ---------------------------------------------------------------------
-- 12.4 Bang gia — nhan vien CHI DOC (Part 4 dong 125)
-- ---------------------------------------------------------------------
CREATE POLICY p_rate_plans_select ON rate_plans FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_rate_plans_owner ON rate_plans FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

CREATE POLICY p_overrides_select ON price_overrides FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_overrides_owner ON price_overrides FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

CREATE POLICY p_surcharges_select ON surcharges FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_surcharges_owner ON surcharges FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

-- ---------------------------------------------------------------------
-- 12.5 Khach hang — thong tin van hanh: ca hai doc/ghi duoc
-- ---------------------------------------------------------------------
CREATE POLICY p_customers_select ON customers FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_customers_insert ON customers FOR INSERT TO authenticated
  WITH CHECK (is_staff_or_owner());
CREATE POLICY p_customers_update ON customers FOR UPDATE TO authenticated
  USING (is_staff_or_owner()) WITH CHECK (is_staff_or_owner());
CREATE POLICY p_customers_delete ON customers FOR DELETE TO authenticated
  USING (is_owner());

-- ---------------------------------------------------------------------
-- 12.6 GIAY TO TUY THAN — chi chu hoac staff duoc cap quyen (V3 muc 7)
-- ---------------------------------------------------------------------
CREATE POLICY p_identity_rw ON customer_identity FOR ALL TO authenticated
  USING (can_view_identity()) WITH CHECK (can_view_identity());

CREATE POLICY p_documents_select ON customer_documents FOR SELECT TO authenticated
  USING (can_view_identity());
CREATE POLICY p_documents_write ON customer_documents FOR INSERT TO authenticated
  WITH CHECK (can_view_identity());
CREATE POLICY p_documents_update ON customer_documents FOR UPDATE TO authenticated
  USING (can_view_identity()) WITH CHECK (can_view_identity());
-- Xoa anh giay to: chi chu, theo chinh sach luu tru (dong 194)
CREATE POLICY p_documents_delete ON customer_documents FOR DELETE TO authenticated
  USING (is_owner());

-- ---------------------------------------------------------------------
-- 12.7 Dat phong / luu tru — doc tu do, ghi qua RPC
-- ---------------------------------------------------------------------
CREATE POLICY p_bookings_select ON bookings FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_bookings_update ON bookings FOR UPDATE TO authenticated
  USING (is_staff_or_owner()) WITH CHECK (is_staff_or_owner());
CREATE POLICY p_bookings_delete ON bookings FOR DELETE TO authenticated
  USING (is_owner());

CREATE POLICY p_stays_select ON stays FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_stays_update ON stays FOR UPDATE TO authenticated
  USING (is_staff_or_owner() AND actual_out IS NULL)
  WITH CHECK (is_staff_or_owner());

CREATE POLICY p_occupants_select ON stay_occupants FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_moves_select ON stay_room_moves FOR SELECT TO authenticated
  USING (is_staff_or_owner());

CREATE POLICY p_decl_select ON residence_declarations FOR SELECT TO authenticated
  USING (is_staff_or_owner());

-- ---------------------------------------------------------------------
-- 12.8 Thue thang
-- ---------------------------------------------------------------------
CREATE POLICY p_contracts_select ON monthly_contracts FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_contracts_owner ON monthly_contracts FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

-- Nhan vien duoc nhap chi so dien nuoc
CREATE POLICY p_meters_select ON meter_readings FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_meters_insert ON meter_readings FOR INSERT TO authenticated
  WITH CHECK (is_staff_or_owner());
CREATE POLICY p_meters_update ON meter_readings FOR UPDATE TO authenticated
  USING (is_staff_or_owner()) WITH CHECK (is_staff_or_owner());
CREATE POLICY p_meters_delete ON meter_readings FOR DELETE TO authenticated
  USING (is_owner());

-- ---------------------------------------------------------------------
-- 12.9 TAI CHINH — chi DOC truc tiep. Moi thay doi qua RPC.
-- Khong co policy INSERT/UPDATE/DELETE -> khong the sua tu client
-- (dong 679-681: khong bao gio xoa giao dich tai chinh).
-- ---------------------------------------------------------------------
CREATE POLICY p_invoices_select ON invoices FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_invoice_items_select ON invoice_items FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_payments_select ON payments FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_deposits_select ON deposits FOR SELECT TO authenticated
  USING (is_staff_or_owner());

-- ---------------------------------------------------------------------
-- 12.10 Chi phi — nhan vien chi thay phieu minh tao
-- ---------------------------------------------------------------------
CREATE POLICY p_expenses_select ON expenses FOR SELECT TO authenticated
  USING (is_owner() OR created_by = auth.uid());
CREATE POLICY p_expenses_insert ON expenses FOR INSERT TO authenticated
  WITH CHECK (is_staff_or_owner() AND created_by = auth.uid());
CREATE POLICY p_expenses_owner_write ON expenses FOR UPDATE TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());
CREATE POLICY p_expenses_owner_delete ON expenses FOR DELETE TO authenticated
  USING (is_owner());

-- ---------------------------------------------------------------------
-- 12.11 Mini-bar — chu quan ly san pham/kho, nhan vien chi ban hang
-- ---------------------------------------------------------------------
CREATE POLICY p_products_select ON products FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_products_owner ON products FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

CREATE POLICY p_inventory_select ON product_inventory FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_inv_tx_select ON inventory_transactions FOR SELECT TO authenticated
  USING (is_staff_or_owner());

CREATE POLICY p_service_orders_select ON service_orders FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_soi_select ON service_order_items FOR SELECT TO authenticated
  USING (is_staff_or_owner());

-- ---------------------------------------------------------------------
-- 12.12 Mau tin & nhat ky chia se Zalo
-- ---------------------------------------------------------------------
CREATE POLICY p_templates_select ON message_templates FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_templates_owner ON message_templates FOR ALL TO authenticated
  USING (is_owner()) WITH CHECK (is_owner());

CREATE POLICY p_share_select ON message_share_logs FOR SELECT TO authenticated
  USING (is_staff_or_owner());
CREATE POLICY p_share_insert ON message_share_logs FOR INSERT TO authenticated
  WITH CHECK (is_staff_or_owner() AND created_by = auth.uid());
CREATE POLICY p_share_update ON message_share_logs FOR UPDATE TO authenticated
  USING (is_staff_or_owner()) WITH CHECK (is_staff_or_owner());

-- ---------------------------------------------------------------------
-- 12.13 Backup & audit — chi chu
-- ---------------------------------------------------------------------
CREATE POLICY p_backup_select ON backup_logs FOR SELECT TO authenticated
  USING (is_owner());
CREATE POLICY p_backup_insert ON backup_logs FOR INSERT TO authenticated
  WITH CHECK (is_owner() AND created_by = auth.uid());

CREATE POLICY p_audit_select ON audit_log FOR SELECT TO authenticated
  USING (is_owner());

-- =====================================================================
-- 12.14 VIEW: view van hanh cho ca hai; view tai chinh KHOA LAI
-- =====================================================================
REVOKE ALL ON v_revenue_daily, v_collections_daily, v_revenue_by_kind,
              v_revenue_by_rental_type, v_pnl_monthly, v_product_sales,
              v_staff_sales, v_damaged_products
  FROM anon, authenticated;

GRANT SELECT ON v_room_board, v_debts, v_residence_queue, v_inventory,
                v_contracts_attention, v_deposits_held
  TO authenticated;

REVOKE ALL ON v_room_board, v_debts, v_residence_queue, v_inventory,
              v_contracts_attention, v_deposits_held
  FROM anon;

-- =====================================================================
-- 12.15 BAO CAO — bao boc trong ham co kiem tra quyen chu
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_report_revenue(p_from DATE, p_to DATE)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi xem duoc bao cao doanh thu.'; END IF;
  RETURN jsonb_build_object(
    'theo_ngay', (SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.ngay), '[]'::JSONB)
                    FROM (SELECT * FROM v_revenue_daily
                           WHERE ngay BETWEEN p_from AND p_to) t),
    'thuc_thu',  (SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.ngay), '[]'::JSONB)
                    FROM (SELECT * FROM v_collections_daily
                           WHERE ngay BETWEEN p_from AND p_to) t),
    'theo_nhom', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
                    FROM (SELECT nhom, SUM(doanh_thu) AS doanh_thu
                            FROM v_revenue_by_kind
                           WHERE ngay BETWEEN p_from AND p_to
                           GROUP BY nhom) t),
    'theo_loai_thue', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
                    FROM (SELECT rental_type, room_type,
                                 SUM(doanh_thu) AS doanh_thu, SUM(so_hoa_don) AS so_hoa_don
                            FROM v_revenue_by_rental_type
                           WHERE ngay BETWEEN p_from AND p_to
                           GROUP BY rental_type, room_type) t),
    'chi_phi_theo_nhom', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
                    FROM (SELECT category, SUM(amount) AS so_tien
                            FROM expenses WHERE spend_date BETWEEN p_from AND p_to
                           GROUP BY category) t),
    'cong_suat', (SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.ngay), '[]'::JSONB)
                    FROM fn_occupancy(p_from, p_to) t)
  );
END;
$$;

CREATE OR REPLACE FUNCTION fn_report_pnl()
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi xem duoc bao cao lai/lo.'; END IF;
  RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.ky DESC), '[]'::JSONB)
            FROM v_pnl_monthly t);
END;
$$;

CREATE OR REPLACE FUNCTION fn_report_minibar(p_from DATE, p_to DATE)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi xem duoc bao cao do uong.'; END IF;
  RETURN jsonb_build_object(
    'theo_san_pham', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
        FROM (SELECT product_id, name, category,
                     SUM(so_luong) AS so_luong, SUM(doanh_thu) AS doanh_thu,
                     SUM(gia_von) AS gia_von, SUM(lai_gop) AS lai_gop,
                     CASE WHEN SUM(doanh_thu) = 0 THEN 0
                          ELSE ROUND(100.0 * SUM(lai_gop) / SUM(doanh_thu), 1) END AS ty_le_lai
                FROM v_product_sales WHERE ngay BETWEEN p_from AND p_to
               GROUP BY product_id, name, category) t),
    'theo_nhan_vien', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
        FROM (SELECT full_name, SUM(so_don) AS so_don, SUM(doanh_thu) AS doanh_thu
                FROM v_staff_sales WHERE ngay BETWEEN p_from AND p_to
               GROUP BY full_name) t),
    'hang_hong', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
        FROM (SELECT name, SUM(so_luong_hong) AS so_luong, SUM(gia_tri_hong) AS gia_tri
                FROM v_damaged_products WHERE ngay BETWEEN p_from AND p_to
               GROUP BY name) t),
    'ton_kho', (SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]'::JSONB)
        FROM (SELECT name, ton_kho, gia_tri_ton, sap_het, min_stock
                FROM v_inventory WHERE is_active) t),
    'gia_tri_ton_tong', (SELECT COALESCE(SUM(gia_tri_ton), 0) FROM v_inventory)
  );
END;
$$;

-- =====================================================================
-- 12.16 RPC phu — nhan vien doi trang thai phong, ghi nhat ky xem CCCD
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_set_room_status(
  p_room_id BIGINT,
  p_status  room_status,
  p_note    TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_r rooms;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_r FROM rooms WHERE id = p_room_id FOR UPDATE;
  IF v_r.id IS NULL THEN RAISE EXCEPTION 'Phong khong ton tai.'; END IF;

  IF EXISTS (SELECT 1 FROM stays WHERE room_id = p_room_id AND actual_out IS NULL)
     AND p_status <> 'dang_thue' THEN
    RAISE EXCEPTION 'Phong % dang co khach, khong doi trang thai duoc.', v_r.code;
  END IF;
  -- Chi chu duoc dat/bo bao tri
  IF (p_status = 'bao_tri' OR v_r.status = 'bao_tri') AND NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc dat hoac bo trang thai bao tri.';
  END IF;

  UPDATE rooms
     SET status = p_status,
         needs_cleaning = CASE WHEN p_status = 'trong' THEN false
                               WHEN p_status = 'dang_ve_sinh' THEN true
                               ELSE needs_cleaning END,
         note = COALESCE(p_note, note)
   WHERE id = p_room_id;

  PERFORM audit('room.set_status', 'rooms', p_room_id,
                jsonb_build_object('tu', v_r.status, 'sang', p_status));
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Ghi nhat ky moi lan xem / tai anh giay to (dong 481)
CREATE OR REPLACE FUNCTION fn_log_identity_access(
  p_customer_id BIGINT,
  p_action      TEXT          -- 'identity.view' | 'document.view' | 'document.download'
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT can_view_identity() THEN
    RAISE EXCEPTION 'Khong co quyen xem thong tin giay to.';
  END IF;
  IF p_action NOT IN ('identity.view','document.view','document.download') THEN
    RAISE EXCEPTION 'Hanh dong khong hop le.';
  END IF;
  PERFORM audit(p_action, 'customers', p_customer_id, NULL);
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- =====================================================================
-- 12.17 KHOI TAO CHU DAU TIEN
-- Chay duoc DUNG MOT LAN, khi bang profiles con trong.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_bootstrap_owner(
  p_username  TEXT,
  p_full_name TEXT
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Phai dang nhap truoc.'; END IF;
  IF EXISTS (SELECT 1 FROM profiles) THEN
    RAISE EXCEPTION 'He thong da co nguoi dung. Hay nho chu nha nghi tao tai khoan.';
  END IF;

  INSERT INTO profiles (id, username, full_name, role,
                        can_view_identity, can_export_identity)
  VALUES (auth.uid(), p_username, p_full_name, 'owner', true, true);

  PERFORM audit('profile.bootstrap_owner', 'profiles', NULL,
                jsonb_build_object('username', p_username));
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- =====================================================================
-- 12.18 STORAGE — 3 bucket RIENG TU, khong bao gio public (V3 dong 187)
-- =====================================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('cccd',    'cccd',    false, 2097152,
     ARRAY['image/jpeg','image/jpg','image/png']),
  ('luutru',  'luutru',  false, 2097152,
     ARRAY['image/jpeg','image/jpg','image/png','application/pdf']),
  ('chungtu', 'chungtu', false, 2097152,
     ARRAY['image/jpeg','image/jpg','image/png','application/pdf'])
ON CONFLICT (id) DO NOTHING;

-- Anh CCCD: chi chu hoac staff duoc cap quyen
CREATE POLICY p_cccd_read ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'cccd' AND can_view_identity());
CREATE POLICY p_cccd_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'cccd' AND can_view_identity());
CREATE POLICY p_cccd_update ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'cccd' AND can_view_identity());
CREATE POLICY p_cccd_delete ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'cccd' AND is_owner());

-- Anh xac nhan khai bao luu tru + chung tu chi phi
CREATE POLICY p_luutru_rw ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'luutru' AND is_staff_or_owner())
  WITH CHECK (bucket_id = 'luutru' AND is_staff_or_owner());

CREATE POLICY p_chungtu_read ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'chungtu' AND is_staff_or_owner());
CREATE POLICY p_chungtu_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'chungtu' AND is_staff_or_owner());
CREATE POLICY p_chungtu_delete ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'chungtu' AND is_owner());

-- =====================================================================
-- 12.19 SIET QUYEN ROLE 'anon' — khong co du lieu khach nao cong khai
-- (V3 dong 516: "No public customer database")
-- Chi role 'authenticated' (da dang nhap) moi tiep can duoc du lieu.
-- =====================================================================
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM anon;

ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES    FROM anon;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON FUNCTIONS FROM anon;

-- =====================================================================
-- 12.20 GHI CHU VE CO CHE AN TOAN CUA VIEW
--
-- Cac view trong migration 11 thuoc so huu cua role 'postgres', dong
-- thoi la chu cua moi bang -> chu bang duoc MIEN RLS. Do do:
--
--   * View van hanh (v_room_board, v_debts, v_residence_queue,
--     v_inventory, v_contracts_attention, v_deposits_held)
--     -> kiem soat bang GRANT SELECT cho 'authenticated' (muc 12.14).
--       Day deu la du lieu nhan vien duoc phep thay, va KHONG view nao
--       tra ve so CCCD / so ho chieu day du.
--
--   * View tai chinh (doanh thu, lai lo, ban hang)
--     -> da REVOKE khoi 'authenticated', chi doc duoc qua
--        fn_report_revenue / fn_report_pnl / fn_report_minibar,
--        moi ham deu kiem tra is_owner() truoc khi tra du lieu.
--
-- Khong dung security_invoker cho cac view nay la CO Y: neu bat len,
-- v_residence_queue se mat kha nang canh bao "thieu thong tin" doi voi
-- nhan vien khong co quyen xem giay to.
-- =====================================================================

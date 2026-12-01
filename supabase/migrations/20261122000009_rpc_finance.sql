-- =====================================================================
-- Migration 09: RPC tai chinh — Check-out, Thanh toan, Huy hoa don,
--               Hoa don thue thang
-- =====================================================================

-- ---------------------------------------------------------------------
-- 9.1 CHECK-OUT  (Module 04)
--
-- p_extra_items: '[{"kind":"dich_vu","description":"Giat ui",
--                   "quantity":1,"unit":"lan","unit_price":50000}]'
-- Tien coc duoc TRU vao hoa don, phan coc con lai van o trang thai
-- "dang giu" (la no phai tra) chu khong bien thanh doanh thu.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_checkout(
  p_stay_id         BIGINT,
  p_actual_out      TIMESTAMPTZ DEFAULT NULL,
  p_discount        BIGINT      DEFAULT 0,
  p_discount_reason TEXT        DEFAULT NULL,
  p_extra_items     JSONB       DEFAULT '[]'::JSONB,
  p_apply_deposit   BOOLEAN     DEFAULT true
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_stay      stays;
  v_room      rooms;
  v_out       TIMESTAMPTZ;
  v_price     JSONB;
  v_item      JSONB;
  v_inv_id    BIGINT;
  v_subtotal  BIGINT := 0;
  v_discount  BIGINT := GREATEST(COALESCE(p_discount, 0), 0);
  v_due       BIGINT;
  v_dep_total BIGINT := 0;
  v_dep       deposits;
  v_total     BIGINT;
  v_max_pct   NUMERIC;
  v_max_amt   BIGINT;
  v_sort      SMALLINT := 0;
  v_amount    BIGINT;
  v_qty       NUMERIC;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_stay FROM stays WHERE id = p_stay_id FOR UPDATE;
  IF v_stay.id IS NULL THEN RAISE EXCEPTION 'Lan o khong ton tai.'; END IF;
  -- Chong tra phong hai lan (dong 351)
  IF v_stay.actual_out IS NOT NULL THEN
    RAISE EXCEPTION 'Lan o nay da tra phong luc %.',
      to_char(v_stay.actual_out AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI');
  END IF;

  SELECT * INTO v_room FROM rooms WHERE id = v_stay.room_id FOR UPDATE;

  v_out := COALESCE(p_actual_out, now());
  IF v_out < v_stay.actual_in THEN
    RAISE EXCEPTION 'Gio tra phong khong the truoc gio nhan phong.';
  END IF;

  -- Con don dich vu chua xac nhan -> chan tra phong de khong mat tien
  IF EXISTS (SELECT 1 FROM service_orders
              WHERE stay_id = p_stay_id AND status = 'mo') THEN
    RAISE EXCEPTION 'Phong con don do uong chua xac nhan. Hay xac nhan hoac huy truoc khi tra phong.';
  END IF;

  -- Tinh tien theo gia DA DONG BANG luc check-in (dong 433)
  v_price := fn_calc_price(v_stay.room_id, v_stay.rental_type, v_stay.actual_in,
                           v_out, v_stay.guest_count, v_stay.expected_out,
                           v_stay.rate_snapshot);
  IF NOT (v_price ->> 'ok')::BOOLEAN THEN
    RAISE EXCEPTION '%', v_price ->> 'message';
  END IF;

  -- ---- Tao hoa don nhap ----
  INSERT INTO invoices (kind, stay_id, customer_id, status, rate_snapshot, created_by)
  VALUES ('phong', p_stay_id, v_stay.customer_id, 'nhap',
          v_stay.rate_snapshot, auth.uid())
  RETURNING id INTO v_inv_id;

  -- ---- Dong tien phong tu pricing engine ----
  FOR v_item IN SELECT jsonb_array_elements(v_price -> 'items')
  LOOP
    v_sort := v_sort + 1;
    v_amount := (v_item ->> 'amount')::BIGINT;
    INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                               unit_price, amount, sort_order)
    VALUES (v_inv_id, v_item ->> 'kind', v_item ->> 'description',
            (v_item ->> 'quantity')::NUMERIC, v_item ->> 'unit',
            (v_item ->> 'unit_price')::BIGINT, v_amount, v_sort);
    v_subtotal := v_subtotal + v_amount;
  END LOOP;

  -- ---- Do uong / mini-bar ghi vao hoa don phong (V3 dong 468) ----
  FOR v_item IN
    SELECT jsonb_build_object(
             'id', soi.id, 'name', p.name, 'unit', p.unit,
             'qty', soi.quantity, 'price', soi.unit_price, 'amount', soi.amount)
      FROM service_orders so
      JOIN service_order_items soi ON soi.service_order_id = so.id
      JOIN products p ON p.id = soi.product_id
     WHERE so.stay_id = p_stay_id
       AND so.status = 'da_xac_nhan'
       AND so.settlement = 'ghi_vao_hoa_don'
       AND so.invoice_id IS NULL
     ORDER BY soi.id
  LOOP
    v_sort := v_sort + 1;
    v_amount := (v_item ->> 'amount')::BIGINT;
    INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                               unit_price, amount, ref_table, ref_id, sort_order)
    VALUES (v_inv_id, 'do_uong', v_item ->> 'name',
            (v_item ->> 'qty')::NUMERIC, v_item ->> 'unit',
            (v_item ->> 'price')::BIGINT, v_amount,
            'service_order_items', (v_item ->> 'id')::BIGINT, v_sort);
    v_subtotal := v_subtotal + v_amount;
  END LOOP;

  UPDATE service_orders SET invoice_id = v_inv_id
   WHERE stay_id = p_stay_id AND status = 'da_xac_nhan'
     AND settlement = 'ghi_vao_hoa_don' AND invoice_id IS NULL;

  -- ---- Dich vu / phi phat sinh nhap tay ----
  FOR v_item IN SELECT jsonb_array_elements(COALESCE(p_extra_items, '[]'::JSONB))
  LOOP
    v_qty    := COALESCE((v_item ->> 'quantity')::NUMERIC, 1);
    v_amount := COALESCE((v_item ->> 'amount')::BIGINT,
                         ROUND(v_qty * (v_item ->> 'unit_price')::BIGINT)::BIGINT);
    CONTINUE WHEN v_amount IS NULL OR v_amount = 0;
    v_sort := v_sort + 1;
    INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                               unit_price, amount, sort_order)
    VALUES (v_inv_id, COALESCE(v_item ->> 'kind', 'dich_vu'),
            COALESCE(v_item ->> 'description', 'Dich vu khac'),
            v_qty, v_item ->> 'unit',
            (v_item ->> 'unit_price')::BIGINT, v_amount, v_sort);
    v_subtotal := v_subtotal + v_amount;
  END LOOP;

  -- ---- Giam gia thu cong: trong han muc; ly do khong bat buoc ----
  IF v_discount > 0 THEN
    IF v_discount > v_subtotal THEN
      RAISE EXCEPTION 'Giam gia (% d) khong duoc lon hon tong tien (% d).',
        v_discount, v_subtotal;
    END IF;
    IF NOT is_owner() THEN
      v_max_pct := COALESCE((setting('staff_max_discount_percent') #>> '{}')::NUMERIC, 0);
      v_max_amt := COALESCE((setting('staff_max_discount_amount')  #>> '{}')::BIGINT, 0);
      IF v_discount > ROUND(v_subtotal * v_max_pct / 100.0)::BIGINT
         OR v_discount > v_max_amt THEN
        RAISE EXCEPTION
          'Vuot han muc giam gia cua nhan vien (toi da % phan tram, hoac % dong). Can chu duyet.',
          v_max_pct, v_max_amt;
      END IF;
    END IF;
  END IF;

  v_due := v_subtotal - v_discount;

  -- ---- Tru tien coc, chi tru tung khoan vua trong so tien con phai tra ----
  IF p_apply_deposit AND v_due > 0 THEN
    FOR v_dep IN
      SELECT * FROM deposits
       WHERE status = 'dang_giu'
         AND customer_id = v_stay.customer_id
         AND contract_id IS NULL
         AND (booking_id IS NULL OR booking_id = v_stay.booking_id)
       ORDER BY taken_at
       FOR UPDATE
    LOOP
      -- Khoan coc lon hon so con phai tra thi giu lai, thu khoan nho hon
      CONTINUE WHEN v_dep.amount > v_due - v_dep_total;
      UPDATE deposits
         SET status = 'da_tru', applied_invoice_id = v_inv_id,
             settled_at = now(), handled_by = auth.uid()
       WHERE id = v_dep.id;
      v_dep_total := v_dep_total + v_dep.amount;
      PERFORM audit('deposit.settle', 'deposits', v_dep.id,
                    jsonb_build_object('invoice_id', v_inv_id, 'amount', v_dep.amount));
      EXIT WHEN v_dep_total >= v_due;
    END LOOP;
  END IF;

  v_total := v_due - v_dep_total;

  -- ---- Chot hoa don ----
  UPDATE invoices
     SET subtotal = v_subtotal,
         discount = v_discount,
         discount_reason = CASE WHEN v_discount > 0 THEN NULLIF(btrim(p_discount_reason), '') END,
         discount_by     = CASE WHEN v_discount > 0 THEN auth.uid() END,
         deposit_applied = v_dep_total,
         total = v_total,
         status = 'da_chot',
         issued_at = now()
   WHERE id = v_inv_id;

  -- ---- Dong lan o ----
  UPDATE stays SET actual_out = v_out, checked_out_by = auth.uid()
   WHERE id = p_stay_id;
  UPDATE stay_occupants SET checkout_at = v_out
   WHERE stay_id = p_stay_id AND checkout_at IS NULL;

  -- ---- Phong chuyen sang dang ve sinh (dong 348) ----
  UPDATE rooms SET status = 'dang_ve_sinh', needs_cleaning = true
   WHERE id = v_stay.room_id;

  IF v_stay.booking_id IS NOT NULL THEN
    UPDATE bookings SET status = 'hoan_thanh' WHERE id = v_stay.booking_id;
  END IF;

  PERFORM audit('stay.checkout', 'stays', p_stay_id,
                jsonb_build_object('invoice_id', v_inv_id, 'subtotal', v_subtotal,
                                   'discount', v_discount, 'coc_tru', v_dep_total,
                                   'con_phai_tra', v_total));

  RETURN jsonb_build_object(
    'ok', true, 'invoice_id', v_inv_id,
    'subtotal', v_subtotal, 'discount', v_discount,
    'deposit_applied', v_dep_total, 'total', v_total,
    'duration', v_price -> 'duration');
END;
$$;

-- ---------------------------------------------------------------------
-- 9.2 GHI THANH TOAN  (Module 09)
-- Chuyen khoan / QR chi tinh la da thu khi co nguoi xac nhan (dong 685).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_record_payment(
  p_invoice_id     BIGINT,
  p_amount         BIGINT,
  p_method         TEXT,
  p_bank_confirmed BOOLEAN DEFAULT NULL,
  p_note           TEXT    DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_inv       invoices;
  v_paid      BIGINT;
  v_remaining BIGINT;
  v_confirmed BOOLEAN;
  v_id        BIGINT;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'So tien thu phai lon hon 0.';
  END IF;

  SELECT * INTO v_inv FROM invoices WHERE id = p_invoice_id FOR UPDATE;
  IF v_inv.id IS NULL THEN RAISE EXCEPTION 'Hoa don khong ton tai.'; END IF;
  IF v_inv.status <> 'da_chot' THEN
    RAISE EXCEPTION 'Chi thu tien tren hoa don da chot.';
  END IF;

  SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM payments WHERE invoice_id = p_invoice_id;
  v_remaining := v_inv.total - v_paid;

  IF v_remaining <= 0 THEN
    RAISE EXCEPTION 'Hoa don % da thu du.', v_inv.code;
  END IF;
  IF p_amount > v_remaining THEN
    RAISE EXCEPTION 'So tien thu (% d) vuot so con lai (% d).', p_amount, v_remaining;
  END IF;

  -- Tien mat ghi nhan ngay. Chuyen khoan/QR mac dinh CHUA xac nhan.
  v_confirmed := CASE
    WHEN p_method = 'tien_mat' THEN true
    ELSE COALESCE(p_bank_confirmed, false)
  END;

  INSERT INTO payments (invoice_id, amount, method, bank_confirmed,
                        confirmed_by, confirmed_at, received_by, note)
  VALUES (p_invoice_id, p_amount, p_method, v_confirmed,
          CASE WHEN v_confirmed THEN auth.uid() END,
          CASE WHEN v_confirmed THEN now() END,
          auth.uid(), p_note)
  RETURNING id INTO v_id;

  PERFORM audit('payment.create', 'payments', v_id,
                jsonb_build_object('invoice_id', p_invoice_id, 'amount', p_amount,
                                   'method', p_method, 'bank_confirmed', v_confirmed));

  RETURN jsonb_build_object('ok', true, 'payment_id', v_id,
                            'con_lai', v_remaining - p_amount);
END;
$$;

-- Xac nhan da nhan duoc tien chuyen khoan
CREATE OR REPLACE FUNCTION fn_confirm_bank_payment(p_payment_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  UPDATE payments
     SET bank_confirmed = true, confirmed_by = auth.uid(), confirmed_at = now()
   WHERE id = p_payment_id AND NOT bank_confirmed;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Khong tim thay thanh toan chua xac nhan voi ma nay.';
  END IF;

  PERFORM audit('payment.confirm', 'payments', p_payment_id, NULL);
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- But toan dao: sua sai KHONG bang cach xoa (dong 679-681)
CREATE OR REPLACE FUNCTION fn_reverse_payment(p_payment_id BIGINT, p_reason TEXT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_p  payments;
  v_id BIGINT;
BEGIN
  IF NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc dao but toan thanh toan.';
  END IF;
  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'Phai nhap ly do dao but toan.';
  END IF;

  SELECT * INTO v_p FROM payments WHERE id = p_payment_id;
  IF v_p.id IS NULL THEN RAISE EXCEPTION 'Thanh toan khong ton tai.'; END IF;
  IF EXISTS (SELECT 1 FROM payments WHERE reverses_id = p_payment_id) THEN
    RAISE EXCEPTION 'Thanh toan nay da duoc dao truoc do.';
  END IF;

  INSERT INTO payments (invoice_id, amount, method, bank_confirmed, confirmed_by,
                        confirmed_at, reverses_id, received_by, note)
  VALUES (v_p.invoice_id, -v_p.amount, v_p.method, true, auth.uid(), now(),
          p_payment_id, auth.uid(), 'Dao but toan: ' || p_reason)
  RETURNING id INTO v_id;

  PERFORM audit('payment.reverse', 'payments', v_id,
                jsonb_build_object('dao_cua', p_payment_id, 'ly_do', p_reason));
  RETURN jsonb_build_object('ok', true, 'payment_id', v_id);
END;
$$;

-- ---------------------------------------------------------------------
-- 9.3 HUY HOA DON — hoan tra coc ve trang thai dang giu
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_void_invoice(p_invoice_id BIGINT, p_reason TEXT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_inv  invoices;
  v_paid BIGINT;
BEGIN
  IF NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc huy hoa don.';
  END IF;
  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'Phai nhap ly do huy hoa don.';
  END IF;

  SELECT * INTO v_inv FROM invoices WHERE id = p_invoice_id FOR UPDATE;
  IF v_inv.id IS NULL THEN RAISE EXCEPTION 'Hoa don khong ton tai.'; END IF;
  IF v_inv.status = 'da_huy' THEN RAISE EXCEPTION 'Hoa don da huy truoc do.'; END IF;

  SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM payments WHERE invoice_id = p_invoice_id;
  IF v_paid <> 0 THEN
    RAISE EXCEPTION 'Hoa don da co % d thanh toan. Hay dao cac but toan thanh toan truoc khi huy.', v_paid;
  END IF;

  -- Tra coc ve trang thai dang giu
  UPDATE deposits
     SET status = 'dang_giu', applied_invoice_id = NULL, settled_at = NULL
   WHERE applied_invoice_id = p_invoice_id AND status = 'da_tru';

  -- Go lien ket don do uong de co the ghi vao hoa don khac
  UPDATE service_orders SET invoice_id = NULL WHERE invoice_id = p_invoice_id;

  UPDATE invoices
     SET status = 'da_huy', voided_at = now(), voided_by = auth.uid(),
         void_reason = p_reason
   WHERE id = p_invoice_id;

  PERFORM audit('invoice.void', 'invoices', p_invoice_id,
                jsonb_build_object('ly_do', p_reason, 'tong', v_inv.total));
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ---------------------------------------------------------------------
-- 9.4 CHOT HOA DON THUE THANG  (Module 07)
-- Tien thue + dien + nuoc + phi khac. Bat buoc co chi so dien nuoc.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_close_monthly_invoice(
  p_contract_id BIGINT,
  p_period      CHAR(7)
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_c        monthly_contracts;
  v_m        meter_readings;
  v_inv_id   BIGINT;
  v_subtotal BIGINT := 0;
  v_amount   BIGINT;
  v_kwh      INT;
  v_m3       INT;
  v_sort     SMALLINT := 0;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;
  IF p_period !~ '^\d{4}-\d{2}$' THEN
    RAISE EXCEPTION 'Ky phai co dang YYYY-MM.';
  END IF;

  SELECT * INTO v_c FROM monthly_contracts WHERE id = p_contract_id FOR UPDATE;
  IF v_c.id IS NULL THEN RAISE EXCEPTION 'Hop dong khong ton tai.'; END IF;

  SELECT * INTO v_m FROM meter_readings
   WHERE contract_id = p_contract_id AND period = p_period;
  IF v_m.id IS NULL THEN
    RAISE EXCEPTION 'Chua nhap chi so dien nuoc ky % cho hop dong %.', p_period, v_c.code;
  END IF;

  IF EXISTS (SELECT 1 FROM invoices
              WHERE contract_id = p_contract_id AND period = p_period
                AND status <> 'da_huy') THEN
    RAISE EXCEPTION 'Hoa don ky % cua hop dong % da ton tai.', p_period, v_c.code;
  END IF;

  INSERT INTO invoices (kind, contract_id, period, customer_id, status,
                        rate_snapshot, created_by)
  VALUES ('phong', p_contract_id, p_period, v_c.customer_id, 'nhap',
          v_c.rate_snapshot, auth.uid())
  RETURNING id INTO v_inv_id;

  -- Tien thue thang
  v_sort := v_sort + 1;
  INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                             unit_price, amount, sort_order)
  VALUES (v_inv_id, 'tien_phong', format('Tien thue thang %s', p_period),
          1, 'thang', v_c.rent_amount, v_c.rent_amount, v_sort);
  v_subtotal := v_subtotal + v_c.rent_amount;

  -- Dien
  v_kwh := v_m.electric_new - v_m.electric_old;
  IF v_kwh > 0 AND v_c.electric_rate > 0 THEN
    v_amount := v_kwh::BIGINT * v_c.electric_rate;
    v_sort := v_sort + 1;
    INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                               unit_price, amount, sort_order)
    VALUES (v_inv_id, 'dien',
            format('Dien: %s - %s = %s kWh', v_m.electric_old, v_m.electric_new, v_kwh),
            v_kwh, 'kWh', v_c.electric_rate, v_amount, v_sort);
    v_subtotal := v_subtotal + v_amount;
  END IF;

  -- Nuoc: theo khoi hoac theo nguoi
  IF v_c.water_rate > 0 THEN
    IF v_c.water_mode = 'khoi' THEN
      v_m3 := v_m.water_new - v_m.water_old;
      IF v_m3 > 0 THEN
        v_amount := v_m3::BIGINT * v_c.water_rate;
        v_sort := v_sort + 1;
        INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                                   unit_price, amount, sort_order)
        VALUES (v_inv_id, 'nuoc_sinh_hoat',
                format('Nuoc: %s - %s = %s khoi', v_m.water_old, v_m.water_new, v_m3),
                v_m3, 'khoi', v_c.water_rate, v_amount, v_sort);
        v_subtotal := v_subtotal + v_amount;
      END IF;
    ELSE
      v_amount := v_m.person_count::BIGINT * v_c.water_rate;
      v_sort := v_sort + 1;
      INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                                 unit_price, amount, sort_order)
      VALUES (v_inv_id, 'nuoc_sinh_hoat',
              format('Nuoc tinh theo nguoi (%s nguoi)', v_m.person_count),
              v_m.person_count, 'nguoi', v_c.water_rate, v_amount, v_sort);
      v_subtotal := v_subtotal + v_amount;
    END IF;
  END IF;

  -- Phi khac (rac, internet, gui xe)
  IF v_c.other_fee > 0 THEN
    v_sort := v_sort + 1;
    INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                               unit_price, amount, sort_order)
    VALUES (v_inv_id, 'phi_khac', 'Phi khac (rac, internet, gui xe)',
            1, 'thang', v_c.other_fee, v_c.other_fee, v_sort);
    v_subtotal := v_subtotal + v_c.other_fee;
  END IF;

  UPDATE invoices
     SET subtotal = v_subtotal, total = v_subtotal,
         status = 'da_chot', issued_at = now()
   WHERE id = v_inv_id;

  PERFORM audit('invoice.close_monthly', 'invoices', v_inv_id,
                jsonb_build_object('contract', v_c.code, 'period', p_period,
                                   'total', v_subtotal));

  RETURN jsonb_build_object('ok', true, 'invoice_id', v_inv_id, 'total', v_subtotal);
END;
$$;

-- ---------------------------------------------------------------------
-- 9.5 CAP NHAT TRANG THAI HOP DONG
-- Goi tu dashboard khi mo app — khong dung cron de khong ton tai nguyen
-- nen free-tier (V3 dong 72).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_refresh_contract_statuses()
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_days INT := COALESCE((setting('contract_expiring_days') #>> '{}')::INT, 30);
  v_n    INT;
BEGIN
  UPDATE monthly_contracts
     SET status = 'het_han'
   WHERE status IN ('hieu_luc','sap_het_han')
     AND end_date < (app_now_vn())::DATE;

  UPDATE monthly_contracts
     SET status = 'sap_het_han'
   WHERE status = 'hieu_luc'
     AND end_date >= (app_now_vn())::DATE
     AND end_date <= (app_now_vn())::DATE + v_days;

  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN jsonb_build_object('ok', true, 'sap_het_han', v_n);
END;
$$;

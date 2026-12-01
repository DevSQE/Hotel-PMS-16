-- =====================================================================
-- Migration 10: RPC NUOC UONG & MINI-BAR
-- Tru ton kho trong transaction. Hoan ton kho khi huy don hop le.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 10.1 NHAP KHO / HANG HONG / KIEM KE DIEU CHINH
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_stock_transaction(
  p_product_id     BIGINT,
  p_kind           inventory_kind,
  p_quantity       INT,
  p_unit_cost      BIGINT  DEFAULT NULL,
  p_note           TEXT    DEFAULT NULL,
  p_create_expense BOOLEAN DEFAULT false
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_p      products;
  v_cur    INT;
  v_delta  INT;
  v_new    INT;
  v_tx_id  BIGINT;
  v_exp_id BIGINT;
BEGIN
  -- Nhap kho / dieu chinh / hang hong: chi chu nha nghi (Part 4 dong 485)
  IF NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc nhap kho va dieu chinh ton kho.';
  END IF;
  IF p_kind = 'ban' THEN
    RAISE EXCEPTION 'Giao dich ban hang duoc ghi tu don dich vu, khong nhap tay o day.';
  END IF;

  SELECT * INTO v_p FROM products WHERE id = p_product_id;
  IF v_p.id IS NULL THEN RAISE EXCEPTION 'San pham khong ton tai.'; END IF;

  SELECT quantity INTO v_cur FROM product_inventory
   WHERE product_id = p_product_id FOR UPDATE;
  v_cur := COALESCE(v_cur, 0);

  -- Quy doi so luong thanh thay doi ton kho
  IF p_kind = 'dieu_chinh' THEN
    -- p_quantity la TON KHO THUC TE sau kiem ke
    v_new   := GREATEST(p_quantity, 0);
    v_delta := v_new - v_cur;
    IF v_delta = 0 THEN
      RETURN jsonb_build_object('ok', true, 'quantity', v_cur,
                                'message', 'Ton kho khong doi.');
    END IF;
  ELSIF p_kind IN ('nhap_kho', 'tra_lai') THEN
    IF p_quantity <= 0 THEN RAISE EXCEPTION 'So luong phai lon hon 0.'; END IF;
    v_delta := p_quantity;
    v_new   := v_cur + v_delta;
  ELSE  -- hong
    IF p_quantity <= 0 THEN RAISE EXCEPTION 'So luong phai lon hon 0.'; END IF;
    v_delta := -p_quantity;
    v_new   := v_cur + v_delta;
    IF v_new < 0 AND NOT COALESCE((setting('allow_negative_stock') #>> '{}')::BOOLEAN, false) THEN
      RAISE EXCEPTION 'Ton kho % khong du (con %, bao hong %).', v_p.name, v_cur, p_quantity;
    END IF;
  END IF;

  INSERT INTO inventory_transactions (product_id, kind, quantity, unit_cost,
                                      note, created_by)
  VALUES (p_product_id, p_kind, v_delta,
          CASE WHEN p_kind = 'nhap_kho' THEN COALESCE(p_unit_cost, v_p.purchase_price) END,
          p_note, auth.uid())
  RETURNING id INTO v_tx_id;

  UPDATE product_inventory SET quantity = v_new, updated_at = now()
   WHERE product_id = p_product_id;

  -- Cap nhat gia nhap moi nhat de bao cao lai gop sat thuc te
  IF p_kind = 'nhap_kho' AND p_unit_cost IS NOT NULL AND p_unit_cost > 0 THEN
    UPDATE products SET purchase_price = p_unit_cost WHERE id = p_product_id;
  END IF;

  -- Ghi luon mot dong chi phi nhap hang
  IF p_kind = 'nhap_kho' AND p_create_expense THEN
    INSERT INTO expenses (spend_date, category, description, amount, created_by)
    VALUES ((app_now_vn())::DATE, 'nhap_do_uong',
            format('Nhap %s x %s', p_quantity, v_p.name),
            p_quantity::BIGINT * COALESCE(p_unit_cost, v_p.purchase_price),
            auth.uid())
    RETURNING id INTO v_exp_id;
  END IF;

  PERFORM audit('inventory.' || p_kind, 'products', p_product_id,
                jsonb_build_object('thay_doi', v_delta, 'ton_truoc', v_cur,
                                   'ton_sau', v_new, 'ghi_chu', p_note));

  RETURN jsonb_build_object('ok', true, 'transaction_id', v_tx_id,
                            'quantity', v_new, 'expense_id', v_exp_id,
                            'canh_bao_het_hang', v_new <= v_p.min_stock);
END;
$$;

-- ---------------------------------------------------------------------
-- 10.2 TAO DON DICH VU (chua tru kho — tru khi XAC NHAN)
-- p_items: '[{"product_id":1,"quantity":2}]'
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_create_service_order(
  p_room_id    BIGINT,
  p_items      JSONB,
  p_stay_id    BIGINT DEFAULT NULL,
  p_settlement TEXT   DEFAULT 'ghi_vao_hoa_don',
  p_note       TEXT   DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_order_id BIGINT;
  v_row      JSONB;
  v_p        products;
  v_qty      INT;
  v_amount   BIGINT;
  v_total    BIGINT := 0;
  v_stay     BIGINT := p_stay_id;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;
  IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Don dich vu phai co it nhat mot san pham.';
  END IF;
  IF p_settlement NOT IN ('tra_ngay', 'ghi_vao_hoa_don') THEN
    RAISE EXCEPTION 'Hinh thuc thanh toan khong hop le.';
  END IF;

  -- Tu tim lan o dang mo cua phong neu khong truyen vao (dong 455)
  IF v_stay IS NULL THEN
    SELECT id INTO v_stay FROM stays
     WHERE room_id = p_room_id AND actual_out IS NULL;
  END IF;
  IF p_settlement = 'ghi_vao_hoa_don' AND v_stay IS NULL THEN
    RAISE EXCEPTION 'Phong khong co khach dang o, khong the ghi vao hoa don phong. '
                    || 'Hay chon hinh thuc "tra ngay".';
  END IF;

  INSERT INTO service_orders (room_id, stay_id, settlement, note, created_by)
  VALUES (p_room_id, v_stay, p_settlement, p_note, auth.uid())
  RETURNING id INTO v_order_id;

  FOR v_row IN SELECT jsonb_array_elements(p_items)
  LOOP
    SELECT * INTO v_p FROM products
     WHERE id = (v_row ->> 'product_id')::BIGINT AND is_active;
    IF v_p.id IS NULL THEN
      RAISE EXCEPTION 'San pham id=% khong ton tai hoac da ngung ban.',
        v_row ->> 'product_id';
    END IF;

    v_qty := COALESCE((v_row ->> 'quantity')::INT, 0);
    IF v_qty <= 0 THEN
      RAISE EXCEPTION 'So luong cua % phai lon hon 0.', v_p.name;
    END IF;
    IF v_p.selling_price <= 0 THEN
      RAISE EXCEPTION 'Chua cau hinh gia ban cho %.', v_p.name;
    END IF;

    v_amount := v_qty::BIGINT * v_p.selling_price;

    -- Dong bang ca gia ban va gia nhap tai thoi diem ban (dong 470)
    INSERT INTO service_order_items (service_order_id, product_id, quantity,
                                     unit_price, unit_cost, amount)
    VALUES (v_order_id, v_p.id, v_qty, v_p.selling_price, v_p.purchase_price, v_amount);
    v_total := v_total + v_amount;
  END LOOP;

  UPDATE service_orders SET total = v_total WHERE id = v_order_id;

  RETURN jsonb_build_object('ok', true, 'service_order_id', v_order_id, 'total', v_total);
END;
$$;

-- ---------------------------------------------------------------------
-- 10.3 XAC NHAN DON — tru ton kho trong transaction
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_confirm_service_order(p_order_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_o        service_orders;
  v_it       RECORD;
  v_cur      INT;
  v_allow    BOOLEAN := COALESCE((setting('allow_negative_stock') #>> '{}')::BOOLEAN, false);
  v_inv_id   BIGINT;
  v_cust     BIGINT;
  v_low      JSONB := '[]'::JSONB;
  v_sort     SMALLINT := 0;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_o FROM service_orders WHERE id = p_order_id FOR UPDATE;
  IF v_o.id IS NULL THEN RAISE EXCEPTION 'Don dich vu khong ton tai.'; END IF;
  IF v_o.status <> 'mo' THEN
    RAISE EXCEPTION 'Don % da o trang thai %, khong xac nhan lai duoc.',
      v_o.code, v_o.status;
  END IF;

  FOR v_it IN
    SELECT soi.*, p.name, p.unit, p.min_stock
      FROM service_order_items soi
      JOIN products p ON p.id = soi.product_id
     WHERE soi.service_order_id = p_order_id
     ORDER BY soi.id
  LOOP
    SELECT quantity INTO v_cur FROM product_inventory
     WHERE product_id = v_it.product_id FOR UPDATE;
    v_cur := COALESCE(v_cur, 0);

    -- Chan ton kho am tru khi chu cho phep (dong 463)
    IF v_cur < v_it.quantity AND NOT v_allow THEN
      RAISE EXCEPTION 'Ton kho % khong du: con %, can %.',
        v_it.name, v_cur, v_it.quantity;
    END IF;

    INSERT INTO inventory_transactions (product_id, kind, quantity,
                                        service_order_item_id, created_by, note)
    VALUES (v_it.product_id, 'ban', -v_it.quantity, v_it.id, auth.uid(),
            'Don ' || v_o.code);

    UPDATE product_inventory
       SET quantity = v_cur - v_it.quantity, updated_at = now()
     WHERE product_id = v_it.product_id;

    IF (v_cur - v_it.quantity) <= v_it.min_stock THEN
      v_low := v_low || jsonb_build_object('san_pham', v_it.name,
                                           'con_lai', v_cur - v_it.quantity,
                                           'ton_toi_thieu', v_it.min_stock);
    END IF;
  END LOOP;

  UPDATE service_orders
     SET status = 'da_xac_nhan', confirmed_at = now(), confirmed_by = auth.uid()
   WHERE id = p_order_id;

  -- Tra ngay -> xuat hoa don dich vu rieng de thu tien
  IF v_o.settlement = 'tra_ngay' THEN
    IF v_o.stay_id IS NOT NULL THEN
      SELECT customer_id INTO v_cust FROM stays WHERE id = v_o.stay_id;
    END IF;
    IF v_cust IS NULL THEN
      v_cust := COALESCE((setting('walkin_customer_id') #>> '{}')::BIGINT, NULL);
    END IF;
    IF v_cust IS NULL THEN
      RAISE EXCEPTION 'Chua cau hinh khach le (walkin_customer_id) trong Cai dat.';
    END IF;

    INSERT INTO invoices (kind, stay_id, customer_id, subtotal, total,
                          status, issued_at, created_by)
    VALUES ('dich_vu', v_o.stay_id, v_cust, v_o.total, v_o.total,
            'da_chot', now(), auth.uid())
    RETURNING id INTO v_inv_id;

    FOR v_it IN
      SELECT soi.*, p.name, p.unit
        FROM service_order_items soi
        JOIN products p ON p.id = soi.product_id
       WHERE soi.service_order_id = p_order_id ORDER BY soi.id
    LOOP
      v_sort := v_sort + 1;
      INSERT INTO invoice_items (invoice_id, kind, description, quantity, unit,
                                 unit_price, amount, ref_table, ref_id, sort_order)
      VALUES (v_inv_id, 'do_uong', v_it.name, v_it.quantity, v_it.unit,
              v_it.unit_price, v_it.amount, 'service_order_items', v_it.id, v_sort);
    END LOOP;

    UPDATE service_orders SET invoice_id = v_inv_id WHERE id = p_order_id;
  END IF;

  PERFORM audit('service_order.confirm', 'service_orders', p_order_id,
                jsonb_build_object('total', v_o.total, 'invoice_id', v_inv_id));

  RETURN jsonb_build_object('ok', true, 'invoice_id', v_inv_id,
                            'total', v_o.total, 'canh_bao_ton_kho', v_low);
END;
$$;

-- ---------------------------------------------------------------------
-- 10.4 HUY DON — hoan ton kho (dong 461)
-- Khong sua hoa don da chot: phai huy hoa don truoc (dong 471).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_cancel_service_order(p_order_id BIGINT, p_reason TEXT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_o   service_orders;
  v_it  RECORD;
  v_st  invoice_status;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;
  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'Phai nhap ly do huy don.';
  END IF;

  SELECT * INTO v_o FROM service_orders WHERE id = p_order_id FOR UPDATE;
  IF v_o.id IS NULL THEN RAISE EXCEPTION 'Don dich vu khong ton tai.'; END IF;
  IF v_o.status = 'da_huy' THEN RAISE EXCEPTION 'Don da huy truoc do.'; END IF;

  IF v_o.invoice_id IS NOT NULL THEN
    SELECT status INTO v_st FROM invoices WHERE id = v_o.invoice_id;
    IF v_st = 'da_chot' THEN
      RAISE EXCEPTION 'Don nay da nam trong hoa don da chot. '
                      || 'Hay huy hoa don truoc (chu nha nghi thuc hien).';
    END IF;
  END IF;

  -- Hoan ton kho neu da tru
  IF v_o.status = 'da_xac_nhan' THEN
    FOR v_it IN
      SELECT soi.id, soi.product_id, soi.quantity, p.name
        FROM service_order_items soi
        JOIN products p ON p.id = soi.product_id
       WHERE soi.service_order_id = p_order_id
    LOOP
      INSERT INTO inventory_transactions (product_id, kind, quantity,
                                          service_order_item_id, created_by, note)
      VALUES (v_it.product_id, 'tra_lai', v_it.quantity, v_it.id, auth.uid(),
              'Huy don ' || v_o.code || ': ' || p_reason);

      UPDATE product_inventory
         SET quantity = quantity + v_it.quantity, updated_at = now()
       WHERE product_id = v_it.product_id;
    END LOOP;
  END IF;

  UPDATE service_orders
     SET status = 'da_huy', cancelled_at = now(), cancelled_by = auth.uid(),
         invoice_id = NULL,
         note = COALESCE(note || E'\n', '') || 'Huy: ' || p_reason
   WHERE id = p_order_id;

  PERFORM audit('service_order.cancel', 'service_orders', p_order_id,
                jsonb_build_object('ly_do', p_reason, 'total', v_o.total));

  RETURN jsonb_build_object('ok', true);
END;
$$;

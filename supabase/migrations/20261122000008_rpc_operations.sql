-- =====================================================================
-- Migration 08: RPC van hanh — Dat phong, Check-in, Check-out,
--               Khai bao luu tru, Doi phong, Gia han
-- Moi ham la MOT transaction (dong 72).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 8.1 HAN CHOT KHAI BAO LUU TRU  (V3 muc 5D)
-- Khong hardcode quy dinh phap luat — doc tu bang settings (dong 325-327).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_declaration_deadline(
  p_arrival  TIMESTAMPTZ,
  p_category guest_category
) RETURNS TIMESTAMPTZ
LANGUAGE plpgsql STABLE
SET search_path = public, pg_temp AS $$
DECLARE
  TZ CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
  v_local   TIMESTAMP := p_arrival AT TIME ZONE TZ;
  v_cutoff  TIME;
  v_morning TIME;
  v_hours   INT;
BEGIN
  IF p_category = 'viet_nam' THEN
    -- Mac dinh: truoc 23:00 ngay den. Den sau 23:00 -> truoc 08:00 hom sau.
    v_cutoff  := COALESCE((setting('deadline_vn_cutoff_time')  #>> '{}')::TIME, TIME '23:00');
    v_morning := COALESCE((setting('deadline_vn_next_morning') #>> '{}')::TIME, TIME '08:00');

    IF v_local::TIME < v_cutoff THEN
      RETURN (v_local::DATE + v_cutoff) AT TIME ZONE TZ;
    ELSE
      RETURN ((v_local::DATE + 1) + v_morning) AT TIME ZONE TZ;
    END IF;
  ELSE
    -- Nguoi nuoc ngoai: trong vong N gio ke tu khi den (mac dinh 12,
    -- cau hinh duoc 24 cho vung sau vung xa).
    v_hours := COALESCE((setting('deadline_foreign_hours') #>> '{}')::INT, 12);
    RETURN p_arrival + make_interval(hours => v_hours);
  END IF;
END;
$$;

-- ---------------------------------------------------------------------
-- 8.2 TAO DAT PHONG  (Module 03)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_create_booking(
  p_room_id      BIGINT,
  p_customer_id  BIGINT,
  p_rental_type  rental_type,
  p_expected_in  TIMESTAMPTZ,
  p_expected_out TIMESTAMPTZ,
  p_guest_count  SMALLINT DEFAULT 1,
  p_source       TEXT     DEFAULT 'truc_tiep',
  p_deposit      BIGINT   DEFAULT 0,
  p_note         TEXT     DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_room  rooms;
  v_price JSONB;
  v_id    BIGINT;
BEGIN
  IF NOT is_staff_or_owner() THEN
    RAISE EXCEPTION 'Khong co quyen.';
  END IF;

  SELECT * INTO v_room FROM rooms WHERE id = p_room_id FOR UPDATE;
  IF v_room.id IS NULL OR NOT v_room.is_active THEN
    RAISE EXCEPTION 'Phong khong ton tai hoac da ngung su dung.';
  END IF;
  -- Phong bao tri khong dat duoc (dong 280)
  IF v_room.status = 'bao_tri' THEN
    RAISE EXCEPTION 'Phong % dang bao tri, khong the dat.', v_room.code;
  END IF;

  -- Kiem tra cau hinh gia truoc (dong 322) — khong tao booking "mu gia"
  v_price := fn_calc_price(p_room_id, p_rental_type, p_expected_in,
                           p_expected_out, p_guest_count, p_expected_out);
  IF NOT (v_price ->> 'ok')::BOOLEAN THEN
    RAISE EXCEPTION '%', v_price ->> 'message';
  END IF;

  BEGIN
    INSERT INTO bookings (
      room_id, customer_id, rental_type, expected_in, expected_out,
      guest_count, source, deposit_amount, note,
      rate_plan_id, rate_snapshot, expected_total, status, created_by)
    VALUES (
      p_room_id, p_customer_id, p_rental_type, p_expected_in, p_expected_out,
      p_guest_count, p_source, GREATEST(COALESCE(p_deposit, 0), 0), p_note,
      (v_price ->> 'rate_plan_id')::BIGINT, v_price -> 'rate_snapshot',
      (v_price ->> 'subtotal')::BIGINT, 'cho_xac_nhan', auth.uid())
    RETURNING id INTO v_id;
  EXCEPTION WHEN exclusion_violation THEN
    RAISE EXCEPTION 'Phong % da co khach trong khoang thoi gian nay.', v_room.code;
  END;

  -- Ghi nhan tien coc nhu mot khoan NO PHAI TRA, khong phai doanh thu
  IF COALESCE(p_deposit, 0) > 0 THEN
    INSERT INTO deposits (customer_id, booking_id, amount, method, handled_by)
    VALUES (p_customer_id, v_id, p_deposit, 'tien_mat', auth.uid());
  END IF;

  IF v_room.status = 'trong' THEN
    UPDATE rooms SET status = 'da_dat' WHERE id = p_room_id;
  END IF;

  PERFORM audit('booking.create', 'bookings', v_id,
                jsonb_build_object('room', v_room.code,
                                   'expected_total', v_price -> 'subtotal'));

  RETURN jsonb_build_object('ok', true, 'booking_id', v_id, 'price', v_price);
END;
$$;

-- ---------------------------------------------------------------------
-- 8.3 HUY DAT PHONG — booking da huy KHONG chan phong (dong 287)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_cancel_booking(
  p_booking_id BIGINT,
  p_reason     TEXT,
  p_no_show    BOOLEAN DEFAULT false
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_b bookings;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;
  IF p_reason IS NULL OR btrim(p_reason) = '' THEN
    RAISE EXCEPTION 'Phai nhap ly do huy.';
  END IF;

  SELECT * INTO v_b FROM bookings WHERE id = p_booking_id FOR UPDATE;
  IF v_b.id IS NULL THEN RAISE EXCEPTION 'Dat phong khong ton tai.'; END IF;
  IF v_b.status = 'da_nhan_phong' THEN
    RAISE EXCEPTION 'Khach da nhan phong, khong the huy. Hay lam thu tuc tra phong.';
  END IF;
  IF v_b.status IN ('da_huy','khong_den','hoan_thanh') THEN
    RAISE EXCEPTION 'Dat phong nay da ket thuc truoc do.';
  END IF;

  UPDATE bookings
     SET status = CASE WHEN p_no_show THEN 'khong_den' ELSE 'da_huy' END,
         note = COALESCE(note || E'\n', '') || 'Huy: ' || p_reason
   WHERE id = p_booking_id;

  -- Giai phong phong neu khong con booking/lan o nao giu
  UPDATE rooms r SET status = 'trong'
   WHERE r.id = v_b.room_id
     AND r.status = 'da_dat'
     AND NOT EXISTS (SELECT 1 FROM bookings b
                      WHERE b.room_id = r.id AND b.id <> p_booking_id
                        AND b.status IN ('cho_xac_nhan','da_xac_nhan'))
     AND NOT EXISTS (SELECT 1 FROM stays s
                      WHERE s.room_id = r.id AND s.actual_out IS NULL);

  PERFORM audit(CASE WHEN p_no_show THEN 'booking.no_show' ELSE 'booking.cancel' END,
                'bookings', p_booking_id, jsonb_build_object('reason', p_reason));

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ---------------------------------------------------------------------
-- 8.4 CHECK-IN  (Module 04)
--
-- p_occupants: mang nguoi o cung, vd
--   '[{"customer_id":12,"guest_type":"viet_nam"}]'
-- Khach dung ten (p_customer_id) tu dong la khach chinh.
-- Moi nguoi o deu duoc tao MOT phieu khai bao luu tru rieng (dong 340).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_checkin(
  p_room_id       BIGINT,
  p_customer_id   BIGINT,
  p_rental_type   rental_type,
  p_expected_out  TIMESTAMPTZ,
  p_guest_count   SMALLINT    DEFAULT 1,
  p_booking_id    BIGINT      DEFAULT NULL,
  p_occupants     JSONB       DEFAULT '[]'::JSONB,
  p_vehicle_plate TEXT        DEFAULT NULL,
  p_note          TEXT        DEFAULT NULL,
  p_actual_in     TIMESTAMPTZ DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_room     rooms;
  v_in       TIMESTAMPTZ := COALESCE(p_actual_in, now());
  v_price    JSONB;
  v_stay_id  BIGINT;
  v_occ_id   BIGINT;
  v_cat      guest_category;
  v_row      JSONB;
  v_cust     BIGINT;
  v_count    INT := 0;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_room FROM rooms WHERE id = p_room_id FOR UPDATE;
  IF v_room.id IS NULL OR NOT v_room.is_active THEN
    RAISE EXCEPTION 'Phong khong ton tai hoac da ngung su dung.';
  END IF;
  IF v_room.status = 'bao_tri' THEN
    RAISE EXCEPTION 'Phong % dang bao tri.', v_room.code;
  END IF;
  -- Phong chua don xong thi chua cho khach vao (dong 231)
  IF v_room.needs_cleaning THEN
    RAISE EXCEPTION 'Phong % chua ve sinh xong.', v_room.code;
  END IF;
  IF EXISTS (SELECT 1 FROM stays WHERE room_id = p_room_id AND actual_out IS NULL) THEN
    RAISE EXCEPTION 'Phong % dang co khach o.', v_room.code;
  END IF;
  IF p_expected_out <= v_in THEN
    RAISE EXCEPTION 'Gio tra phong du kien phai sau gio nhan phong.';
  END IF;

  -- Xac nhan cau hinh gia (dong 322). Thieu gia -> CHAN check-in.
  v_price := fn_calc_price(p_room_id, p_rental_type, v_in, p_expected_out,
                           p_guest_count, p_expected_out);
  IF NOT (v_price ->> 'ok')::BOOLEAN THEN
    RAISE EXCEPTION '%', v_price ->> 'message';
  END IF;

  INSERT INTO stays (
    booking_id, room_id, customer_id, rental_type, actual_in, expected_out,
    guest_count, vehicle_plate, rate_plan_id, rate_snapshot, note, checked_in_by)
  VALUES (
    p_booking_id, p_room_id, p_customer_id, p_rental_type, v_in, p_expected_out,
    p_guest_count, p_vehicle_plate,
    (v_price ->> 'rate_plan_id')::BIGINT, v_price -> 'rate_snapshot',
    p_note, auth.uid())
  RETURNING id INTO v_stay_id;

  -- ---- Khach chinh ----
  SELECT COALESCE(guest_category, 'viet_nam') INTO v_cat
    FROM customer_identity WHERE customer_id = p_customer_id;
  v_cat := COALESCE(v_cat, 'viet_nam');

  INSERT INTO stay_occupants (stay_id, customer_id, guest_type, is_primary_guest, checkin_at)
  VALUES (v_stay_id, p_customer_id, v_cat, true, v_in)
  RETURNING id INTO v_occ_id;

  INSERT INTO residence_declarations (
    stay_id, occupant_id, guest_category, declaration_type, declaration_deadline)
  VALUES (
    v_stay_id, v_occ_id, v_cat,
    CASE WHEN v_cat = 'viet_nam' THEN 'luu_tru' ELSE 'tam_tru' END,
    fn_declaration_deadline(v_in, v_cat));
  v_count := 1;

  -- ---- Nguoi o cung ----
  FOR v_row IN SELECT jsonb_array_elements(COALESCE(p_occupants, '[]'::JSONB))
  LOOP
    v_cust := (v_row ->> 'customer_id')::BIGINT;
    CONTINUE WHEN v_cust IS NULL OR v_cust = p_customer_id;

    SELECT COALESCE(guest_category, 'viet_nam') INTO v_cat
      FROM customer_identity WHERE customer_id = v_cust;
    v_cat := COALESCE((v_row ->> 'guest_type')::guest_category, v_cat, 'viet_nam');

    INSERT INTO stay_occupants (stay_id, customer_id, guest_type, is_primary_guest, checkin_at)
    VALUES (v_stay_id, v_cust, v_cat, false, v_in)
    ON CONFLICT (stay_id, customer_id) DO NOTHING
    RETURNING id INTO v_occ_id;

    IF v_occ_id IS NOT NULL THEN
      INSERT INTO residence_declarations (
        stay_id, occupant_id, guest_category, declaration_type, declaration_deadline)
      VALUES (
        v_stay_id, v_occ_id, v_cat,
        CASE WHEN v_cat = 'viet_nam' THEN 'luu_tru' ELSE 'tam_tru' END,
        fn_declaration_deadline(v_in, v_cat));
      v_count := v_count + 1;
    END IF;
  END LOOP;

  UPDATE rooms SET status = 'dang_thue' WHERE id = p_room_id;

  IF p_booking_id IS NOT NULL THEN
    UPDATE bookings SET status = 'da_nhan_phong' WHERE id = p_booking_id;
  END IF;

  PERFORM audit('stay.checkin', 'stays', v_stay_id,
                jsonb_build_object('room', v_room.code,
                                   'so_nguoi_o', v_count,
                                   'du_kien', v_price -> 'subtotal'));

  RETURN jsonb_build_object(
    'ok', true, 'stay_id', v_stay_id,
    'so_phieu_khai_bao', v_count,
    'price', v_price);
END;
$$;

-- ---------------------------------------------------------------------
-- 8.5 CAP NHAT PHIEU KHAI BAO LUU TRU  (V3 muc 5C buoc 7)
-- Ung dung KHONG tu gui len cong Cong an — nhan vien tu nhap tren
-- https://tbltkbtt.bocongan.gov.vn/ roi quay lai cap nhat o day.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_update_declaration(
  p_declaration_id BIGINT,
  p_status         declaration_status,
  p_reference      TEXT DEFAULT NULL,
  p_evidence_path  TEXT DEFAULT NULL,
  p_notes          TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_d residence_declarations;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_d FROM residence_declarations
   WHERE id = p_declaration_id FOR UPDATE;
  IF v_d.id IS NULL THEN RAISE EXCEPTION 'Phieu khai bao khong ton tai.'; END IF;

  IF p_status = 'da_xac_nhan' AND COALESCE(btrim(p_reference), '') = '' THEN
    RAISE EXCEPTION 'Phai nhap ma xac nhan tu cong Cong an khi danh dau da xac nhan.';
  END IF;

  UPDATE residence_declarations
     SET declaration_status        = p_status,
         official_reference_number = COALESCE(p_reference, official_reference_number),
         evidence_path             = COALESCE(p_evidence_path, evidence_path),
         notes                     = COALESCE(p_notes, notes),
         submitted_at = CASE
             WHEN p_status IN ('cho_xac_nhan','da_xac_nhan')
             THEN COALESCE(submitted_at, now()) ELSE submitted_at END,
         responsible_user_id = CASE
             WHEN p_status IN ('cho_xac_nhan','da_xac_nhan')
             THEN COALESCE(responsible_user_id, auth.uid()) ELSE responsible_user_id END
   WHERE id = p_declaration_id;

  PERFORM audit('declaration.update', 'residence_declarations', p_declaration_id,
                jsonb_build_object('status', p_status, 'reference', p_reference));

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ---------------------------------------------------------------------
-- 8.6 THEM NGUOI O VAO PHONG DANG O  (V3 muc 5E)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_add_occupant(
  p_stay_id     BIGINT,
  p_customer_id BIGINT,
  p_guest_type  guest_category DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_stay   stays;
  v_cat    guest_category;
  v_occ_id BIGINT;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_stay FROM stays WHERE id = p_stay_id FOR UPDATE;
  IF v_stay.id IS NULL THEN RAISE EXCEPTION 'Lan o khong ton tai.'; END IF;
  IF v_stay.actual_out IS NOT NULL THEN
    RAISE EXCEPTION 'Khach da tra phong, khong the them nguoi o.';
  END IF;

  SELECT COALESCE(guest_category, 'viet_nam') INTO v_cat
    FROM customer_identity WHERE customer_id = p_customer_id;
  v_cat := COALESCE(p_guest_type, v_cat, 'viet_nam');

  INSERT INTO stay_occupants (stay_id, customer_id, guest_type, checkin_at)
  VALUES (p_stay_id, p_customer_id, v_cat, now())
  ON CONFLICT (stay_id, customer_id) DO NOTHING
  RETURNING id INTO v_occ_id;

  IF v_occ_id IS NULL THEN
    RAISE EXCEPTION 'Nguoi nay da co trong danh sach o cua phong.';
  END IF;

  INSERT INTO residence_declarations (
    stay_id, occupant_id, guest_category, declaration_type, declaration_deadline)
  VALUES (
    p_stay_id, v_occ_id, v_cat,
    CASE WHEN v_cat = 'viet_nam' THEN 'luu_tru' ELSE 'tam_tru' END,
    fn_declaration_deadline(now(), v_cat));

  UPDATE stays SET guest_count = guest_count + 1 WHERE id = p_stay_id;

  PERFORM audit('stay.add_occupant', 'stay_occupants', v_occ_id,
                jsonb_build_object('stay_id', p_stay_id, 'customer_id', p_customer_id));

  RETURN jsonb_build_object('ok', true, 'occupant_id', v_occ_id);
END;
$$;

-- ---------------------------------------------------------------------
-- 8.7 DOI PHONG / GIA HAN
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_move_room(
  p_stay_id    BIGINT,
  p_to_room_id BIGINT,
  p_reason     TEXT
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_stay stays;
  v_to   rooms;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_stay FROM stays WHERE id = p_stay_id FOR UPDATE;
  IF v_stay.id IS NULL OR v_stay.actual_out IS NOT NULL THEN
    RAISE EXCEPTION 'Lan o khong ton tai hoac da ket thuc.';
  END IF;

  SELECT * INTO v_to FROM rooms WHERE id = p_to_room_id FOR UPDATE;
  IF v_to.id IS NULL OR NOT v_to.is_active THEN
    RAISE EXCEPTION 'Phong dich khong ton tai.';
  END IF;
  IF v_to.status <> 'trong' OR v_to.needs_cleaning THEN
    RAISE EXCEPTION 'Phong % khong san sang (trang thai: %).', v_to.code, v_to.status;
  END IF;

  INSERT INTO stay_room_moves (stay_id, from_room_id, to_room_id, reason, moved_by)
  VALUES (p_stay_id, v_stay.room_id, p_to_room_id, p_reason, auth.uid());

  UPDATE rooms SET status = 'dang_ve_sinh', needs_cleaning = true WHERE id = v_stay.room_id;
  UPDATE rooms SET status = 'dang_thue' WHERE id = p_to_room_id;
  UPDATE stays SET room_id = p_to_room_id WHERE id = p_stay_id;
  UPDATE service_orders SET room_id = p_to_room_id
   WHERE stay_id = p_stay_id AND status = 'mo';

  PERFORM audit('stay.move_room', 'stays', p_stay_id,
                jsonb_build_object('tu_phong', v_stay.room_id,
                                   'sang_phong', p_to_room_id, 'ly_do', p_reason));

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION fn_extend_stay(
  p_stay_id          BIGINT,
  p_new_expected_out TIMESTAMPTZ
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_stay  stays;
  v_price JSONB;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_stay FROM stays WHERE id = p_stay_id FOR UPDATE;
  IF v_stay.id IS NULL OR v_stay.actual_out IS NOT NULL THEN
    RAISE EXCEPTION 'Lan o khong ton tai hoac da ket thuc.';
  END IF;
  IF p_new_expected_out <= v_stay.expected_out THEN
    RAISE EXCEPTION 'Thoi gian gia han phai sau gio tra phong du kien hien tai.';
  END IF;

  -- Khong duoc dap vao dat phong ke tiep cua chinh phong do
  IF EXISTS (
    SELECT 1 FROM bookings b
     WHERE b.room_id = v_stay.room_id
       AND b.status IN ('cho_xac_nhan','da_xac_nhan')
       AND COALESCE(b.id, -1) <> COALESCE(v_stay.booking_id, -1)
       AND tstzrange(b.expected_in, b.expected_out, '[)')
           && tstzrange(v_stay.expected_out, p_new_expected_out, '[)')
  ) THEN
    RAISE EXCEPTION 'Khong gia han duoc: phong da co khach dat trong khoang thoi gian nay.';
  END IF;

  UPDATE stays SET expected_out = p_new_expected_out WHERE id = p_stay_id;

  -- Tinh lai theo gia DA DONG BANG luc check-in
  v_price := fn_calc_price(v_stay.room_id, v_stay.rental_type, v_stay.actual_in,
                           p_new_expected_out, v_stay.guest_count,
                           p_new_expected_out, v_stay.rate_snapshot);

  PERFORM audit('stay.extend', 'stays', p_stay_id,
                jsonb_build_object('den', p_new_expected_out,
                                   'du_kien_moi', v_price -> 'subtotal'));

  RETURN jsonb_build_object('ok', true, 'price', v_price);
END;
$$;

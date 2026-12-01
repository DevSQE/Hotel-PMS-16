-- =====================================================================
-- Migration 07: PRICING ENGINE  (Module 05)
--
-- MOI phep tinh tien deu nam o day. Frontend goi de XEM TRUOC,
-- backend goi LAI khi chot — khong bao gio tin so tien tu client.
--
-- Nguyen tac (dong 428-438):
--   * Khong tu bia gia. Thieu cau hinh -> tra loi loi, CHAN check-in.
--   * Khong tron lan nhieu phuong phap tinh gia.
--   * Luon tra ve bang ke chi tiet tung dong.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 7.1 Lay rate plan dang ap dung + ghi de gia le/Tet
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_resolve_rate(
  p_room_type   room_type,
  p_rental_type rental_type,
  p_at          TIMESTAMPTZ DEFAULT now()
) RETURNS JSONB
LANGUAGE plpgsql STABLE
SET search_path = public, pg_temp AS $$
DECLARE
  v_plan   rate_plans;
  v_config JSONB;
  v_ovr    price_overrides;
BEGIN
  SELECT * INTO v_plan
  FROM rate_plans
  WHERE room_type = p_room_type
    AND rental_type = p_rental_type
    AND effective_from <= p_at
    AND (effective_to IS NULL OR effective_to > p_at)
  ORDER BY version DESC
  LIMIT 1;

  IF v_plan.id IS NULL THEN
    RETURN jsonb_build_object(
      'ok', false,
      'error', 'CHUA_CAU_HINH_GIA',
      'message', format('Chua cau hinh gia cho phong %s - thue theo %s. '
                        || 'Vao Cai dat > Bang gia de nhap.', p_room_type, p_rental_type)
    );
  END IF;

  v_config := v_plan.config;

  -- Gia le / Tet ghi de len gia goc (dong 425)
  SELECT * INTO v_ovr
  FROM price_overrides
  WHERE is_active
    AND rental_type = p_rental_type
    AND (room_type IS NULL OR room_type = p_room_type)
    AND (p_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE BETWEEN from_date AND to_date
  ORDER BY (room_type IS NOT NULL) DESC, id DESC   -- uu tien ban ghi cu the hon
  LIMIT 1;

  IF v_ovr.id IS NOT NULL THEN
    v_config := v_config || v_ovr.config;         -- key cua override thang
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'rate_plan_id', v_plan.id,
    'version', v_plan.version,
    'override_label', v_ovr.label,
    'config', v_config
  );
END;
$$;

-- ---------------------------------------------------------------------
-- 7.2 PRICING ENGINE
--
-- Tra ve JSONB:
--   { ok, rate_plan_id, rate_snapshot, duration{...},
--     items[ {kind,description,quantity,unit,unit_price,amount} ],
--     subtotal }
-- Hoac { ok:false, error, message }
--
-- p_rate_snapshot: khi tinh lai cho mot lan o DA check-in, truyen
-- snapshot da dong bang vao day -> gia khong bao gio doi (dong 433).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_calc_price(
  p_room_id       BIGINT,
  p_rental_type   rental_type,
  p_time_in       TIMESTAMPTZ,
  p_time_out      TIMESTAMPTZ,
  p_guest_count   SMALLINT   DEFAULT 1,
  p_expected_out  TIMESTAMPTZ DEFAULT NULL,
  p_rate_snapshot JSONB      DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql STABLE
SET search_path = public, pg_temp AS $$
DECLARE
  TZ CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
  v_room        rooms;
  v_resolved    JSONB;
  v_cfg         JSONB;
  v_plan_id     BIGINT;
  v_items       JSONB := '[]'::JSONB;
  v_subtotal    BIGINT := 0;
  v_in_l        TIMESTAMP;
  v_out_l       TIMESTAMP;
  v_exp_l       TIMESTAMP;
  v_minutes     NUMERIC;
  v_duration    JSONB := '{}'::JSONB;

  -- gio
  v_grace       INT;
  v_step        INT;
  v_billable    NUMERIC;
  v_units       INT;
  v_hours       NUMERIC;
  v_min_hours   NUMERIC;
  v_p_first     BIGINT;
  v_p_next      BIGINT;
  v_extra_hours NUMERIC;

  -- dem / ngay
  v_t_start     TIME;
  v_t_end       TIME;
  v_night_start DATE;
  v_units_n     INT;         -- so dem hoac so ngay
  v_std_out     TIMESTAMP;
  v_over_min    NUMERIC;
  v_late_hours  INT;
  v_late_fee    BIGINT;
  v_base        BIGINT;
  v_rule        TEXT;

  -- dai_ngay
  v_pct         NUMERIC := 0;
  v_tier        JSONB;
  v_unit_price  BIGINT;

  -- khach them
  v_sur         surcharges;
  v_extra_guest INT;
  v_mult        NUMERIC;
  v_amount      BIGINT;
BEGIN
  SELECT * INTO v_room FROM rooms WHERE id = p_room_id;
  IF v_room.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PHONG_KHONG_TON_TAI',
                              'message', 'Phong khong ton tai.');
  END IF;

  IF p_time_out IS NULL OR p_time_out <= p_time_in THEN
    RETURN jsonb_build_object('ok', false, 'error', 'THOI_GIAN_KHONG_HOP_LE',
      'message', 'Gio tra phong phai sau gio nhan phong.');
  END IF;

  -- Lay cau hinh gia
  IF p_rate_snapshot IS NOT NULL THEN
    v_cfg     := p_rate_snapshot -> 'config';
    v_plan_id := (p_rate_snapshot ->> 'rate_plan_id')::BIGINT;
    IF v_cfg IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'SNAPSHOT_LOI',
        'message', 'Ban ghi gia da luu bi loi, khong tinh duoc tien.');
    END IF;
    v_resolved := p_rate_snapshot;
  ELSE
    v_resolved := fn_resolve_rate(v_room.room_type, p_rental_type, p_time_in);
    IF NOT (v_resolved ->> 'ok')::BOOLEAN THEN
      RETURN v_resolved;
    END IF;
    v_cfg     := v_resolved -> 'config';
    v_plan_id := (v_resolved ->> 'rate_plan_id')::BIGINT;
  END IF;

  v_in_l  := p_time_in  AT TIME ZONE TZ;
  v_out_l := p_time_out AT TIME ZONE TZ;
  v_exp_l := COALESCE(p_expected_out, p_time_out) AT TIME ZONE TZ;
  v_minutes := EXTRACT(EPOCH FROM (v_out_l - v_in_l)) / 60.0;

  -- ===================================================================
  -- THEO GIO
  -- ===================================================================
  IF p_rental_type = 'gio' THEN
    v_p_first   := COALESCE((v_cfg ->> 'gia_gio_dau')::BIGINT, 0);
    v_p_next    := COALESCE((v_cfg ->> 'gia_gio_tiep')::BIGINT, 0);
    v_min_hours := COALESCE((v_cfg ->> 'so_gio_toi_thieu')::NUMERIC, 1);
    v_step      := COALESCE((v_cfg ->> 'buoc_tinh_phut')::INT, 60);
    v_grace     := COALESCE((v_cfg ->> 'an_han_phut')::INT, 0);

    IF v_p_first <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'CHUA_CAU_HINH_GIA',
        'message', format('Chua nhap gia gio dau cho phong %s.', v_room.room_type));
    END IF;
    IF v_step NOT IN (15, 30, 60) THEN v_step := 60; END IF;

    -- Tru thoi gian an han, lam tron LEN theo buoc tinh
    v_billable := GREATEST(v_minutes - v_grace, 0);
    v_units    := CEIL(v_billable / v_step)::INT;
    v_hours    := (v_units * v_step) / 60.0;
    v_hours    := GREATEST(v_hours, v_min_hours);

    -- Gio dau tinh tron goi, phan con lai tinh theo gia gio tiep
    v_items := v_items || jsonb_build_object(
      'kind', 'tien_phong', 'description', 'Gio dau',
      'quantity', 1, 'unit', 'gio', 'unit_price', v_p_first, 'amount', v_p_first);
    v_subtotal := v_subtotal + v_p_first;

    IF v_hours > 1 THEN
      v_extra_hours := v_hours - 1;
      v_amount := ROUND(v_extra_hours * v_p_next)::BIGINT;
      v_items := v_items || jsonb_build_object(
        'kind', 'tien_phong',
        'description', format('Gio tiep theo (%s gio)', trim(to_char(v_extra_hours, 'FM999990.09'))),
        'quantity', v_extra_hours, 'unit', 'gio',
        'unit_price', v_p_next, 'amount', v_amount);
      v_subtotal := v_subtotal + v_amount;
    END IF;

    -- Phu thu qua gio: tinh MOT lan khi tra tre so voi gio du kien
    IF p_expected_out IS NOT NULL
       AND COALESCE((v_cfg ->> 'phu_thu_qua_gio')::BIGINT, 0) > 0
       AND v_out_l > v_exp_l + make_interval(mins => v_grace) THEN
      v_amount := (v_cfg ->> 'phu_thu_qua_gio')::BIGINT;
      v_items := v_items || jsonb_build_object(
        'kind', 'qua_gio', 'description', 'Phu thu qua gio du kien',
        'quantity', 1, 'unit', 'lan', 'unit_price', v_amount, 'amount', v_amount);
      v_subtotal := v_subtotal + v_amount;
    END IF;

    v_units_n := 1;
    v_duration := jsonb_build_object('phut', ROUND(v_minutes), 'gio_tinh_tien', v_hours);

  -- ===================================================================
  -- QUA DEM
  -- ===================================================================
  ELSIF p_rental_type = 'dem' THEN
    v_base    := COALESCE((v_cfg ->> 'gia')::BIGINT, 0);
    v_t_start := COALESCE((v_cfg ->> 'gio_bat_dau')::TIME, TIME '22:00');
    v_t_end   := COALESCE((v_cfg ->> 'gio_ket_thuc')::TIME, TIME '12:00');
    v_grace   := COALESCE((v_cfg ->> 'cho_tre_phut')::INT, 0);
    v_late_fee:= COALESCE((v_cfg ->> 'phu_thu_tre_moi_gio')::BIGINT, 0);
    v_rule    := COALESCE(v_cfg ->> 'quy_tac_vuot', 'phu_thu_gio');

    IF v_base <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'CHUA_CAU_HINH_GIA',
        'message', format('Chua nhap gia qua dem cho phong %s.', v_room.room_type));
    END IF;

    -- Dem bat dau tu ngay nao: khach den sau gio_bat_dau -> dem cua hom nay;
    -- khach den rang sang (truoc gio_ket_thuc) -> thuoc dem hom truoc.
    IF v_in_l::TIME >= v_t_start THEN
      v_night_start := v_in_l::DATE;
    ELSE
      v_night_start := v_in_l::DATE - 1;
    END IF;

    v_units_n := GREATEST(1, (v_out_l::DATE - v_night_start));
    v_std_out := (v_night_start + v_units_n) + v_t_end;
    v_over_min := EXTRACT(EPOCH FROM (v_out_l - v_std_out)) / 60.0;

    -- Vuot qua gio tra chuan
    IF v_over_min > v_grace THEN
      IF v_rule = 'chuyen_sang_ngay' THEN
        v_units_n  := v_units_n + CEIL((v_over_min - v_grace) / 1440.0)::INT;
        v_std_out  := (v_night_start + v_units_n) + v_t_end;
        v_over_min := 0;
      END IF;
    ELSE
      v_over_min := 0;
    END IF;

    v_amount := v_base * v_units_n;
    v_items := v_items || jsonb_build_object(
      'kind', 'tien_phong',
      'description', format('Qua dem (%s dem, %s - %s)', v_units_n, v_t_start, v_t_end),
      'quantity', v_units_n, 'unit', 'dem', 'unit_price', v_base, 'amount', v_amount);
    v_subtotal := v_subtotal + v_amount;

    IF v_over_min > v_grace AND v_late_fee > 0 THEN
      v_late_hours := CEIL((v_over_min - v_grace) / 60.0)::INT;
      v_amount := v_late_hours::BIGINT * v_late_fee;
      v_items := v_items || jsonb_build_object(
        'kind', 'qua_gio',
        'description', format('Tra phong tre %s gio', v_late_hours),
        'quantity', v_late_hours, 'unit', 'gio',
        'unit_price', v_late_fee, 'amount', v_amount);
      v_subtotal := v_subtotal + v_amount;
    END IF;

    v_duration := jsonb_build_object('so_dem', v_units_n,
                                     'tre_phut', GREATEST(ROUND(v_over_min), 0));

  -- ===================================================================
  -- THEO NGAY  /  DAI NGAY
  -- ===================================================================
  ELSIF p_rental_type IN ('ngay', 'dai_ngay') THEN
    IF p_rental_type = 'dai_ngay' THEN
      v_t_start := COALESCE((v_cfg ->> 'gio_nhan')::TIME, TIME '14:00');
      v_t_end   := COALESCE((v_cfg ->> 'gio_tra')::TIME,  TIME '12:00');
    END IF;
    v_grace   := COALESCE((v_cfg ->> 'cho_tre_phut')::INT, 0);
    v_late_fee:= COALESCE((v_cfg ->> 'phi_tra_tre_moi_gio')::BIGINT, 0);

    IF p_rental_type = 'ngay' THEN
      v_base := COALESCE((v_cfg ->> 'gia')::BIGINT, 0);
    ELSE
      v_base := COALESCE((v_cfg ->> 'gia_moi_ngay')::BIGINT, 0);
    END IF;

    IF v_base <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'CHUA_CAU_HINH_GIA',
        'message', format('Chua nhap gia theo %s cho phong %s.',
                          p_rental_type, v_room.room_type));
    END IF;

    -- Chinh sach tra som: 'khong_hoan' -> tinh theo gio du kien
    IF p_rental_type = 'ngay'
       AND COALESCE(v_cfg ->> 'chinh_sach_tra_som', 'khong_hoan') = 'khong_hoan'
       AND p_expected_out IS NOT NULL AND v_out_l < v_exp_l THEN
      v_out_l := v_exp_l;
    END IF;

    IF p_rental_type = 'ngay' THEN
      -- Theo ngay: gio bat dau = gio nhan thuc te (p_time_in);
      -- gio ket thuc = gio nhan vien nhap khi nhan phong (p_expected_out).
      -- Khong co p_expected_out -> khong co gio ket thuc de so -> khong phu thu tre.
      v_std_out  := v_exp_l;
      v_units_n  := GREATEST(1, (LEAST(v_out_l, v_std_out)::DATE - v_in_l::DATE));
      v_over_min := CASE WHEN p_expected_out IS NULL THEN 0
                         ELSE EXTRACT(EPOCH FROM (v_out_l - v_std_out)) / 60.0 END;
    ELSE
      v_units_n  := GREATEST(1, (v_out_l::DATE - v_in_l::DATE));
      v_std_out  := (v_in_l::DATE + v_units_n) + v_t_end;
      v_over_min := EXTRACT(EPOCH FROM (v_out_l - v_std_out)) / 60.0;
    END IF;
    IF p_rental_type = 'ngay' THEN
      v_t_start := v_in_l::TIME;      -- chi de ghi tren dong hoa don
      v_t_end   := v_std_out::TIME;
    END IF;

    IF v_over_min <= v_grace THEN v_over_min := 0; END IF;

    IF p_rental_type = 'dai_ngay' THEN
      v_min_hours := COALESCE((v_cfg ->> 'so_ngay_toi_thieu')::NUMERIC, 1);
      v_units_n := GREATEST(v_units_n, v_min_hours::INT);

      -- Bac giam gia: lay bac cao nhat ma so ngay dat duoc
      FOR v_tier IN
        SELECT jsonb_array_elements(COALESCE(v_cfg -> 'bac_giam_gia', '[]'::JSONB))
      LOOP
        IF v_units_n >= COALESCE((v_tier ->> 'tu_ngay')::INT, 999999) THEN
          v_pct := GREATEST(v_pct, COALESCE((v_tier ->> 'giam_phan_tram')::NUMERIC, 0));
        END IF;
      END LOOP;
      v_pct := LEAST(GREATEST(v_pct, 0), 100);
    END IF;

    -- Giam gia theo bac duoc ap truc tiep vao don gia (KHONG dung o
    -- invoices.discount — cho do danh rieng cho giam gia thu cong co ly do)
    v_unit_price := ROUND(v_base * (100 - v_pct) / 100.0)::BIGINT;
    v_amount := v_unit_price * v_units_n;

    v_items := v_items || jsonb_build_object(
      'kind', 'tien_phong',
      'description', CASE WHEN v_pct > 0
        THEN format('Thue %s ngay (da giam %s%%, %s - %s)',
                    v_units_n, trim(to_char(v_pct,'FM999990.09')), v_t_start, v_t_end)
        ELSE format('Thue %s ngay (%s - %s)', v_units_n, v_t_start, v_t_end) END,
      'quantity', v_units_n, 'unit', 'ngay',
      'unit_price', v_unit_price, 'amount', v_amount);
    v_subtotal := v_subtotal + v_amount;

    IF v_over_min > 0 AND v_late_fee > 0 THEN
      v_late_hours := CEIL(v_over_min / 60.0)::INT;
      v_amount := v_late_hours::BIGINT * v_late_fee;
      v_items := v_items || jsonb_build_object(
        'kind', 'qua_gio',
        'description', format('Tra phong tre %s gio', v_late_hours),
        'quantity', v_late_hours, 'unit', 'gio',
        'unit_price', v_late_fee, 'amount', v_amount);
      v_subtotal := v_subtotal + v_amount;
    END IF;

    v_duration := jsonb_build_object('so_ngay', v_units_n,
                                     'giam_phan_tram', v_pct,
                                     'tre_phut', GREATEST(ROUND(v_over_min), 0));

  -- ===================================================================
  -- THEO THANG — tra ve tien thue mot ky. Dien/nuoc do
  -- fn_close_monthly_invoice() cong them.
  -- ===================================================================
  ELSIF p_rental_type = 'thang' THEN
    v_base := COALESCE((v_cfg ->> 'gia')::BIGINT, 0);
    IF v_base <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'CHUA_CAU_HINH_GIA',
        'message', format('Chua nhap gia thue thang cho phong %s.', v_room.room_type));
    END IF;

    v_units_n := 1;
    v_items := v_items || jsonb_build_object(
      'kind', 'tien_phong', 'description', 'Tien thue thang',
      'quantity', 1, 'unit', 'thang', 'unit_price', v_base, 'amount', v_base);
    v_subtotal := v_subtotal + v_base;
    v_duration := jsonb_build_object('so_thang', 1);
  END IF;

  -- ===================================================================
  -- PHU THU KHACH VUOT  (dong 421)
  -- ===================================================================
  v_extra_guest := GREATEST(COALESCE(p_guest_count, 1) - v_room.max_guests, 0);
  IF v_extra_guest > 0 THEN
    SELECT * INTO v_sur FROM surcharges
    WHERE code = 'khach_them' AND is_active LIMIT 1;

    IF v_sur.id IS NOT NULL AND v_sur.unit_price > 0 THEN
      v_mult := CASE v_sur.unit
                  WHEN 'nguoi' THEN 1
                  WHEN 'dem'   THEN v_units_n
                  WHEN 'ngay'  THEN v_units_n
                  ELSE 1
                END;
      v_amount := ROUND(v_extra_guest * v_sur.unit_price * v_mult)::BIGINT;
      v_items := v_items || jsonb_build_object(
        'kind', 'khach_them',
        'description', format('Phu thu %s khach vuot (toi da %s khach/phong)',
                              v_extra_guest, v_room.max_guests),
        'quantity', v_extra_guest * v_mult, 'unit', v_sur.unit,
        'unit_price', v_sur.unit_price, 'amount', v_amount);
      v_subtotal := v_subtotal + v_amount;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'rate_plan_id', v_plan_id,
    'rate_snapshot', jsonb_build_object(
        'rate_plan_id', v_plan_id,
        'version', v_resolved -> 'version',
        'override_label', v_resolved -> 'override_label',
        'config', v_cfg,
        'frozen_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SSOF')),
    'room_code', v_room.code,
    'room_type', v_room.room_type,
    'rental_type', p_rental_type,
    'duration', v_duration,
    'items', v_items,
    'subtotal', v_subtotal
  );
END;
$$;

COMMENT ON FUNCTION fn_calc_price IS
  'Pricing engine tap trung. Tra ve bang ke chi tiet + subtotal, hoac '
  'ok=false khi chua cau hinh gia (khong bao gio tu bia gia).';

-- ---------------------------------------------------------------------
-- 7.3 Cap nhat bang gia = tao version moi (khong UPDATE version cu)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_update_rate_plan(
  p_room_type   room_type,
  p_rental_type rental_type,
  p_config      JSONB
) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_next_version INT;
  v_new_id       BIGINT;
BEGIN
  IF NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc sua bang gia.';
  END IF;

  -- Dong version dang mo
  UPDATE rate_plans SET effective_to = now()
  WHERE room_type = p_room_type AND rental_type = p_rental_type
    AND effective_to IS NULL;

  SELECT COALESCE(MAX(version), 0) + 1 INTO v_next_version
  FROM rate_plans WHERE room_type = p_room_type AND rental_type = p_rental_type;

  INSERT INTO rate_plans (room_type, rental_type, version, config, created_by)
  VALUES (p_room_type, p_rental_type, v_next_version, p_config, auth.uid())
  RETURNING id INTO v_new_id;

  PERFORM audit('price.update', 'rate_plans', v_new_id,
                jsonb_build_object('room_type', p_room_type,
                                   'rental_type', p_rental_type,
                                   'version', v_next_version,
                                   'config', p_config));
  RETURN v_new_id;
END;
$$;

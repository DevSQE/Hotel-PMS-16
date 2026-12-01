-- =====================================================================
-- 17. DOI TEN PHONG & THEM PHONG MOI (chi chu)
-- Lich su o / dat phong / hoa don / do uong / khai bao tro toi room_id (khong phai ten),
-- nen doi ten KHONG lam mat hay sua du lieu cu: moi noi tu hien ten moi.
-- Phong moi dung chung bang gia theo room_type (rate_plans) nen khong can nhap lai gia.
-- =====================================================================

-- Ten phong duy nhat khong phan biet hoa thuong
CREATE UNIQUE INDEX IF NOT EXISTS uq_rooms_code_ci ON rooms (lower(btrim(code)));

CREATE OR REPLACE FUNCTION fn_add_room(
  p_code       TEXT,
  p_floor      SMALLINT,
  p_room_type  room_type,
  p_max_guests SMALLINT DEFAULT NULL
) RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_code TEXT := btrim(COALESCE(p_code, ''));
  v_id   BIGINT;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi them duoc phong.'; END IF;
  IF v_code = '' OR length(v_code) > 12 THEN
    RAISE EXCEPTION 'Ten phong khong duoc de trong va toi da 12 ky tu.';
  END IF;
  IF p_floor IS NULL OR p_floor NOT BETWEEN 0 AND 30 THEN
    RAISE EXCEPTION 'Tang khong hop le.';
  END IF;
  IF EXISTS (SELECT 1 FROM rooms WHERE lower(btrim(code)) = lower(v_code)) THEN
    RAISE EXCEPTION 'Da co phong ten "%".', v_code;
  END IF;

  INSERT INTO rooms (code, floor, room_type, max_guests, sort_order)
  VALUES (v_code, p_floor, p_room_type,
          COALESCE(p_max_guests, CASE WHEN p_room_type = 'doi' THEN 2 ELSE 1 END),
          COALESCE((SELECT MAX(sort_order) FROM rooms), 0) + 1)
  RETURNING id INTO v_id;

  PERFORM audit('room.add', 'rooms', v_id,
                jsonb_build_object('code', v_code, 'floor', p_floor, 'room_type', p_room_type));
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION fn_rename_room(p_room_id BIGINT, p_new_code TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_new TEXT := btrim(COALESCE(p_new_code, ''));
  v_old TEXT;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi doi duoc ten phong.'; END IF;
  IF v_new = '' OR length(v_new) > 12 THEN
    RAISE EXCEPTION 'Ten phong khong duoc de trong va toi da 12 ky tu.';
  END IF;

  SELECT code INTO v_old FROM rooms WHERE id = p_room_id FOR UPDATE;
  IF v_old IS NULL THEN RAISE EXCEPTION 'Phong khong ton tai.'; END IF;
  IF v_old = v_new THEN RETURN; END IF;

  IF EXISTS (SELECT 1 FROM rooms
              WHERE lower(btrim(code)) = lower(v_new) AND id <> p_room_id) THEN
    RAISE EXCEPTION 'Da co phong ten "%".', v_new;
  END IF;

  UPDATE rooms SET code = v_new WHERE id = p_room_id;
  PERFORM audit('room.rename', 'rooms', p_room_id,
                jsonb_build_object('cu', v_old, 'moi', v_new));
END;
$$;

REVOKE ALL ON FUNCTION fn_add_room(TEXT, SMALLINT, room_type, SMALLINT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION fn_rename_room(BIGINT, TEXT)                     FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION fn_add_room(TEXT, SMALLINT, room_type, SMALLINT) TO authenticated;
GRANT EXECUTE ON FUNCTION fn_rename_room(BIGINT, TEXT)                     TO authenticated;

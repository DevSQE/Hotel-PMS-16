-- =====================================================================
-- Migration 14: Dia chi cong khai bao luu tru — CAU HINH DUOC
--
-- Dia chi KHONG nam trong ma nguon frontend. No nam o bang settings,
-- key 'police_portal_url'. Nha nuoc doi website thi chu nha nghi tu
-- sua trong Cai dat, khong can sua code va trien khai lai.
--
-- Doi dia chi KHONG dung den residence_declarations: phieu khai bao,
-- ma xac nhan va lich su deu giu nguyen.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 14.1 Rang buoc o tang database: key nay BUOC phai la HTTPS hop le
-- Bao ve ca khi ai do UPDATE thang vao bang settings.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_validate_setting_url()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
  v_url TEXT;
BEGIN
  IF NEW.key <> 'police_portal_url' THEN
    RETURN NEW;
  END IF;

  v_url := btrim(NEW.value #>> '{}');

  IF v_url IS NULL OR v_url = '' THEN
    RAISE EXCEPTION 'Dia chi cong khai bao khong duoc de trong.';
  END IF;
  IF v_url !~ '^https://' THEN
    RAISE EXCEPTION 'Dia chi cong khai bao phai dung HTTPS (dang nhap: %).', v_url;
  END IF;
  -- https:// + ten mien co dau cham + phan duoi tuy chon
  IF v_url !~ '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?(/[^[:space:]]*)?$' THEN
    RAISE EXCEPTION 'Dia chi cong khai bao khong hop le: %.', v_url;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_settings_validate_url
  BEFORE INSERT OR UPDATE ON settings
  FOR EACH ROW EXECUTE FUNCTION tg_validate_setting_url();

-- ---------------------------------------------------------------------
-- 14.2 Doc dia chi dang dung — ai dang nhap cung goi duoc
-- Tra ve ca co 'hop le' de frontend biet khi nao phai KHOA nut lai.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_police_portal_url()
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_row  settings;
  v_url  TEXT;
  v_name TEXT;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  SELECT * INTO v_row FROM settings WHERE key = 'police_portal_url';
  v_url := btrim(COALESCE(v_row.value #>> '{}', ''));

  SELECT full_name INTO v_name FROM profiles WHERE id = v_row.updated_by;

  IF v_url = '' THEN
    RETURN jsonb_build_object('ok', false, 'url', NULL,
      'message', 'Chua cau hinh dia chi cong khai bao.');
  END IF;
  IF v_url !~ '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?(/[^[:space:]]*)?$' THEN
    RETURN jsonb_build_object('ok', false, 'url', v_url,
      'message', 'Dia chi cong khai bao khong hop le hoac khong dung HTTPS.');
  END IF;

  RETURN jsonb_build_object(
    'ok', true, 'url', v_url,
    'updated_at', v_row.updated_at,
    'updated_by', COALESCE(v_name, 'He thong'));
END;
$$;

-- ---------------------------------------------------------------------
-- 14.3 Doi dia chi — CHI CHU NHA NGHI. Moi lan doi deu ghi audit_log.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_set_police_portal_url(p_url TEXT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_new TEXT := btrim(COALESCE(p_url, ''));
  v_old TEXT;
BEGIN
  -- Nhan vien khong duoc sua (Part 4 + V3 muc 5C.4)
  IF NOT is_owner() THEN
    RAISE EXCEPTION 'Chi chu nha nghi duoc doi dia chi cong khai bao luu tru.';
  END IF;

  IF v_new = '' THEN
    RAISE EXCEPTION 'Dia chi cong khai bao khong duoc de trong.';
  END IF;
  IF v_new !~ '^https://' THEN
    RAISE EXCEPTION 'Dia chi phai dung HTTPS.';
  END IF;
  IF v_new !~ '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?(/[^[:space:]]*)?$' THEN
    RAISE EXCEPTION 'Dia chi khong hop le: %.', v_new;
  END IF;

  SELECT btrim(COALESCE(value #>> '{}', '')) INTO v_old
    FROM settings WHERE key = 'police_portal_url';

  IF v_old = v_new THEN
    RETURN jsonb_build_object('ok', true, 'url', v_new, 'changed', false);
  END IF;

  INSERT INTO settings (key, value, label, updated_by, updated_at)
  VALUES ('police_portal_url', to_jsonb(v_new),
          'Cong khai bao luu tru / tam tru cua Bo Cong an', auth.uid(), now())
  ON CONFLICT (key) DO UPDATE
    SET value = EXCLUDED.value, updated_by = auth.uid(), updated_at = now();

  -- Ghi nguoi sua va thoi diem sua
  PERFORM audit('settings.police_portal_url', 'settings', NULL,
                jsonb_build_object('cu', v_old, 'moi', v_new));

  RETURN jsonb_build_object('ok', true, 'url', v_new, 'changed', true, 'cu', v_old);
END;
$$;

COMMENT ON FUNCTION fn_set_police_portal_url IS
  'Doi dia chi cong khai bao luu tru. Chi chu nha nghi. Bat buoc HTTPS. '
  'Ghi audit_log kem dia chi cu, dia chi moi, nguoi sua va thoi diem. '
  'Khong dung den residence_declarations — lich su khai bao giu nguyen.';

-- ---------------------------------------------------------------------
-- 14.4 Dam bao key da ton tai va dung chuan (cho ban cai dat cu)
-- ---------------------------------------------------------------------
INSERT INTO settings (key, value, label)
VALUES ('police_portal_url', '"https://tbltkbtt.bocongan.gov.vn/"',
        'Cong khai bao luu tru / tam tru cua Bo Cong an')
ON CONFLICT (key) DO NOTHING;

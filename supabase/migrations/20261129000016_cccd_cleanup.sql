-- =====================================================================
-- 16. DON ANH CCCD CU  (chi chu; chi xoa ANH, giu ho so/hoa don/khai bao)
--
-- LUU Y KY THUAT: xoa dong trong storage.objects bang SQL KHONG xoa file that
-- (Supabase de lai file mo coi). Vi vay quy trinh la 3 buoc:
--   1) fn_cccd_cleanup_list(p_days)      -> danh sach khach du dieu kien + duong dan anh
--   2) Frontend goi Storage API remove(paths) tren bucket 'cccd' (chu co quyen xoa)
--   3) fn_cccd_cleanup_confirm(ids,days) -> xoa duong dan khoi DB, danh dau da_xoa, ghi audit
-- Khong dung toi bang gia, phong, kho, hoa don, khai bao.
-- Anh CCCD KHONG nam trong file backup (chi backup du lieu), nen xoa xong khong khoi phuc duoc.
-- =====================================================================

-- Mot khach du dieu kien khi: khong dang o, khong co dat phong sap toi, khong co hop dong
-- thue thang con hieu luc, khong con khai bao luu tru chua xong, va lan hoat dong cuoi
-- (tra phong / het hop dong) da qua p_days ngay. Khach chua tung o -> giu lai.
CREATE OR REPLACE FUNCTION fn_cccd_eligible(p_customer_id BIGINT, p_days INT)
RETURNS BOOLEAN
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_last TIMESTAMPTZ;
BEGIN
  IF EXISTS (SELECT 1 FROM stays s
              WHERE s.actual_out IS NULL
                AND (s.customer_id = p_customer_id
                     OR EXISTS (SELECT 1 FROM stay_occupants o
                                 WHERE o.stay_id = s.id AND o.customer_id = p_customer_id)))
  THEN RETURN false; END IF;

  IF EXISTS (SELECT 1 FROM bookings b
              WHERE b.customer_id = p_customer_id
                AND b.status IN ('cho_xac_nhan','da_xac_nhan'))
  THEN RETURN false; END IF;

  IF EXISTS (SELECT 1 FROM monthly_contracts c
              WHERE c.customer_id = p_customer_id
                AND (c.status IN ('hieu_luc','sap_het_han') OR c.end_date >= app_now_vn()::date))
  THEN RETURN false; END IF;

  IF EXISTS (SELECT 1 FROM residence_declarations d
               JOIN stay_occupants o ON o.id = d.occupant_id
              WHERE o.customer_id = p_customer_id
                AND d.declaration_status NOT IN ('da_xac_nhan','khong_ap_dung'))
  THEN RETURN false; END IF;

  SELECT GREATEST(
           (SELECT MAX(COALESCE(s.actual_out, s.expected_out)) FROM stays s
             WHERE s.customer_id = p_customer_id
                OR EXISTS (SELECT 1 FROM stay_occupants o
                            WHERE o.stay_id = s.id AND o.customer_id = p_customer_id)),
           (SELECT MAX(c.end_date)::timestamptz FROM monthly_contracts c
             WHERE c.customer_id = p_customer_id))
    INTO v_last;

  RETURN v_last IS NOT NULL AND v_last < now() - make_interval(days => p_days);
END;
$$;

-- Buoc 1: danh sach (chi doc)
CREATE OR REPLACE FUNCTION fn_cccd_cleanup_list(p_days INT DEFAULT 365)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_rows JSONB;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi don duoc anh CCCD.'; END IF;
  IF p_days NOT BETWEEN 30 AND 3650 THEN
    RAISE EXCEPTION 'So ngay phai tu 30 den 3650.';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'doc_id',        d.id,
           'customer_id',   d.customer_id,
           'ho_ten',        c.full_name,
           'du_dieu_kien',  fn_cccd_eligible(d.customer_id, p_days),
           'paths',         to_jsonb(ARRAY_REMOVE(ARRAY[d.front_image_path, d.back_image_path], NULL))
         ) ORDER BY c.full_name), '[]'::jsonb)
    INTO v_rows
    FROM customer_documents d
    JOIN customers c ON c.id = d.customer_id
   WHERE d.retention_status = 'dang_luu'
     AND (d.front_image_path IS NOT NULL OR d.back_image_path IS NOT NULL);

  RETURN jsonb_build_object('ok', true, 'so_ngay', p_days, 'khach', v_rows);
END;
$$;

-- Buoc 3: sau khi frontend da xoa file that bang Storage API
CREATE OR REPLACE FUNCTION fn_cccd_cleanup_confirm(p_doc_ids BIGINT[], p_days INT DEFAULT 365)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_done BIGINT[] := '{}';
  v_skip BIGINT[] := '{}';
  v_id   BIGINT;
  v_cust BIGINT;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi don duoc anh CCCD.'; END IF;
  IF p_days NOT IN (180, 365) THEN
    RAISE EXCEPTION 'Chi cho phep moc 6 thang (180 ngay) hoac 1 nam (365 ngay).';
  END IF;

  FOREACH v_id IN ARRAY COALESCE(p_doc_ids, '{}') LOOP
    SELECT customer_id INTO v_cust FROM customer_documents
     WHERE id = v_id AND retention_status = 'dang_luu';
    IF v_cust IS NOT NULL AND fn_cccd_eligible(v_cust, p_days) THEN
      UPDATE customer_documents
         SET front_image_path = NULL, back_image_path = NULL,
             retention_status = 'da_xoa'
       WHERE id = v_id;
      v_done := v_done || v_id;
    ELSE
      v_skip := v_skip || v_id;
    END IF;
  END LOOP;

  IF array_length(v_done, 1) > 0 THEN
    PERFORM audit('cccd.cleanup', 'customer_documents', NULL,
                  jsonb_build_object('so_ngay', p_days, 'doc_ids', to_jsonb(v_done),
                                     'so_khach', array_length(v_done, 1)));
  END IF;

  RETURN jsonb_build_object('ok', true, 'da_don', to_jsonb(v_done), 'bo_qua', to_jsonb(v_skip));
END;
$$;

REVOKE ALL ON FUNCTION fn_cccd_eligible(BIGINT, INT)      FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION fn_cccd_cleanup_list(INT)          FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION fn_cccd_cleanup_confirm(BIGINT[], INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION fn_cccd_cleanup_list(INT)              TO authenticated;
GRANT EXECUTE ON FUNCTION fn_cccd_cleanup_confirm(BIGINT[], INT) TO authenticated;

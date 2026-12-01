-- =====================================================================
-- Migration 11: VIEW & BAO CAO  (Module 01, 08)
--
-- Dinh nghia tai chinh (dong 611-623):
--   * Doanh thu ghi nhan  = subtotal - discount cua hoa don DA CHOT
--   * Thuc thu            = thanh toan DA XAC NHAN + tien coc da tru
--   * Cong no             = total - thanh toan da xac nhan
--   * Ket qua hoat dong   = doanh thu ghi nhan - chi phi trong ky
--   * Tien coc dang giu   = NO PHAI TRA, KHONG phai doanh thu (dong 625-627)
-- Moi con so deu tinh tu du lieu that, khong co so lieu gia.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 11.1 SO DO PHONG  (Module 02 — the phong)
-- ---------------------------------------------------------------------
CREATE VIEW v_room_board AS
SELECT
  r.id                AS room_id,
  r.code,
  r.floor,
  r.room_type,
  r.max_guests,
  r.status,
  r.needs_cleaning,
  r.note,
  r.sort_order,
  s.id                AS stay_id,
  c.full_name         AS guest_name,
  c.phone             AS guest_phone,
  s.rental_type,
  s.actual_in,
  s.expected_out,
  s.guest_count,
  (SELECT COUNT(*) FROM stay_occupants o WHERE o.stay_id = s.id) AS occupant_count,
  -- So phieu khai bao luu tru chua xong cua phong nay
  (SELECT COUNT(*) FROM residence_declarations d
    WHERE d.stay_id = s.id AND d.declaration_status = 'chua_khai')  AS decl_pending,
  -- Do uong da xac nhan chua ghi vao hoa don
  (SELECT COALESCE(SUM(so.total), 0) FROM service_orders so
    WHERE so.stay_id = s.id AND so.status = 'da_xac_nhan'
      AND so.settlement = 'ghi_vao_hoa_don' AND so.invoice_id IS NULL) AS drinks_pending,
  -- Dat phong ke tiep cua phong
  nb.next_booking_in,
  nb.next_guest
FROM rooms r
LEFT JOIN stays s ON s.room_id = r.id AND s.actual_out IS NULL
LEFT JOIN customers c ON c.id = s.customer_id
LEFT JOIN LATERAL (
  SELECT b.expected_in AS next_booking_in, cu.full_name AS next_guest
    FROM bookings b
    JOIN customers cu ON cu.id = b.customer_id
   WHERE b.room_id = r.id
     AND b.status IN ('cho_xac_nhan','da_xac_nhan')
     AND b.expected_in >= now()
   ORDER BY b.expected_in
   LIMIT 1
) nb ON true
WHERE r.is_active;

-- ---------------------------------------------------------------------
-- 11.2 CONG NO  (khong co bang rieng — DRY)
-- ---------------------------------------------------------------------
CREATE VIEW v_debts AS
SELECT
  i.id                AS invoice_id,
  i.code,
  i.kind,
  i.customer_id,
  c.full_name,
  c.phone,
  i.stay_id,
  i.contract_id,
  i.period,
  i.total,
  COALESCE(p.paid, 0)              AS da_thu,
  i.total - COALESCE(p.paid, 0)    AS con_lai,
  i.issued_at,
  (app_now_vn())::DATE - (i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS so_ngay
FROM invoices i
JOIN customers c ON c.id = i.customer_id
LEFT JOIN LATERAL (
  SELECT COALESCE(SUM(amount), 0) AS paid
    FROM payments pm
   WHERE pm.invoice_id = i.id AND pm.bank_confirmed
) p ON true
WHERE i.status = 'da_chot'
  AND i.total - COALESCE(p.paid, 0) <> 0;

-- ---------------------------------------------------------------------
-- 11.3 KHAI BAO LUU TRU — danh sach can xu ly  (V3 muc 5B)
-- Khong tra ve so CCCD day du: che bot de khong lo o danh sach chung.
-- ---------------------------------------------------------------------
CREATE VIEW v_residence_queue AS
SELECT
  d.id                AS declaration_id,
  d.stay_id,
  d.occupant_id,
  r.code              AS room_code,
  c.id                AS customer_id,
  c.full_name,
  d.guest_category,
  d.declaration_type,
  d.declaration_status,
  d.declaration_deadline,
  d.submitted_at,
  d.official_reference_number,
  d.notes,
  o.checkin_at,
  s.expected_out,
  s.actual_out,
  -- Qua han = chua khai VA da qua han chot
  (d.declaration_status = 'chua_khai' AND d.declaration_deadline < now()) AS qua_han,
  -- Du lieu da day du chua (dong 334)
  (ci.customer_id IS NOT NULL
   AND ci.address IS NOT NULL
   AND ci.dob IS NOT NULL
   AND (
     (d.guest_category = 'viet_nam'   AND ci.cccd_number IS NOT NULL)
     OR
     (d.guest_category = 'nuoc_ngoai' AND ci.passport_number IS NOT NULL
      AND ci.nationality IS NOT NULL)
   )) AS du_thong_tin,
  CASE
    WHEN d.declaration_status = 'da_xac_nhan'  THEN 'xanh'
    WHEN d.declaration_status = 'cho_xac_nhan' THEN 'vang'
    WHEN d.declaration_status = 'khong_ap_dung' THEN 'xam'
    ELSE 'do'
  END AS mau_trang_thai
FROM residence_declarations d
JOIN stay_occupants o ON o.id = d.occupant_id
JOIN stays s          ON s.id = d.stay_id
JOIN rooms r          ON r.id = s.room_id
JOIN customers c      ON c.id = o.customer_id
LEFT JOIN customer_identity ci ON ci.customer_id = c.id;

-- ---------------------------------------------------------------------
-- 11.4 DOANH THU GHI NHAN theo ngay
-- ---------------------------------------------------------------------
CREATE VIEW v_revenue_daily AS
SELECT
  (i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  COUNT(*)                                            AS so_hoa_don,
  SUM(i.subtotal)                                     AS tong_truoc_giam,
  SUM(i.discount)                                     AS giam_gia,
  SUM(i.subtotal - i.discount)                        AS doanh_thu_ghi_nhan
FROM invoices i
WHERE i.status = 'da_chot'
GROUP BY 1;

-- ---------------------------------------------------------------------
-- 11.5 THUC THU theo ngay  (chi tinh thanh toan DA XAC NHAN + coc da tru)
-- ---------------------------------------------------------------------
CREATE VIEW v_collections_daily AS
SELECT ngay, SUM(so_tien) AS thuc_thu FROM (
  SELECT (pm.paid_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
         pm.amount AS so_tien
    FROM payments pm
   WHERE pm.bank_confirmed
  UNION ALL
  SELECT (i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE,
         i.deposit_applied
    FROM invoices i
   WHERE i.status = 'da_chot' AND i.deposit_applied > 0
) t
GROUP BY ngay;

-- ---------------------------------------------------------------------
-- 11.6 DOANH THU theo nhom (phong / do uong / dien nuoc / dich vu)
-- Tach doanh thu phong khoi doanh thu do uong (V3 dong 469)
-- ---------------------------------------------------------------------
CREATE VIEW v_revenue_by_kind AS
SELECT
  (i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  CASE
    WHEN it.kind IN ('tien_phong','qua_gio','khach_them') THEN 'phong'
    WHEN it.kind = 'do_uong'                              THEN 'do_uong'
    WHEN it.kind IN ('dien','nuoc_sinh_hoat')             THEN 'dien_nuoc'
    ELSE 'dich_vu'
  END                AS nhom,
  SUM(it.amount)     AS doanh_thu
FROM invoice_items it
JOIN invoices i ON i.id = it.invoice_id
WHERE i.status = 'da_chot'
GROUP BY 1, 2;

-- ---------------------------------------------------------------------
-- 11.7 DOANH THU theo loai thue va loai phong
-- ---------------------------------------------------------------------
CREATE VIEW v_revenue_by_rental_type AS
SELECT
  (i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  COALESCE(s.rental_type, 'thang'::rental_type)        AS rental_type,
  COALESCE(r.room_type, r2.room_type)                  AS room_type,
  SUM(i.subtotal - i.discount)                         AS doanh_thu,
  COUNT(*)                                             AS so_hoa_don
FROM invoices i
LEFT JOIN stays s             ON s.id = i.stay_id
LEFT JOIN rooms r             ON r.id = s.room_id
LEFT JOIN monthly_contracts m ON m.id = i.contract_id
LEFT JOIN rooms r2            ON r2.id = m.room_id
WHERE i.status = 'da_chot' AND i.kind = 'phong'
GROUP BY 1, 2, 3;

-- ---------------------------------------------------------------------
-- 11.8 TIEN COC DANG GIU — no phai tra
-- ---------------------------------------------------------------------
CREATE VIEW v_deposits_held AS
SELECT d.id, d.customer_id, c.full_name, c.phone,
       d.amount, d.taken_at, d.booking_id, d.contract_id, d.note
FROM deposits d
JOIN customers c ON c.id = d.customer_id
WHERE d.status = 'dang_giu';

-- ---------------------------------------------------------------------
-- 11.9 KET QUA HOAT DONG theo thang
-- ---------------------------------------------------------------------
CREATE VIEW v_pnl_monthly AS
WITH rev AS (
  SELECT to_char((i.issued_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE, 'YYYY-MM') AS ky,
         SUM(i.subtotal - i.discount) AS doanh_thu
    FROM invoices i WHERE i.status = 'da_chot' GROUP BY 1
), exp AS (
  SELECT to_char(e.spend_date, 'YYYY-MM') AS ky, SUM(e.amount) AS chi_phi
    FROM expenses e GROUP BY 1
), col AS (
  SELECT to_char(c.ngay, 'YYYY-MM') AS ky, SUM(c.thuc_thu) AS thuc_thu
    FROM v_collections_daily c GROUP BY 1
), ky AS (
  SELECT ky FROM rev
  UNION SELECT ky FROM exp
  UNION SELECT ky FROM col
)
SELECT
  k.ky,
  COALESCE(rev.doanh_thu, 0)  AS doanh_thu_ghi_nhan,
  COALESCE(col.thuc_thu, 0)   AS thuc_thu,
  COALESCE(exp.chi_phi, 0)    AS chi_phi,
  COALESCE(rev.doanh_thu, 0) - COALESCE(exp.chi_phi, 0) AS ket_qua_hoat_dong
FROM ky k
LEFT JOIN rev ON rev.ky = k.ky
LEFT JOIN exp ON exp.ky = k.ky
LEFT JOIN col ON col.ky = k.ky;

-- ---------------------------------------------------------------------
-- 11.10 MINI-BAR: ton kho, hang sap het, lai gop
-- ---------------------------------------------------------------------
CREATE VIEW v_inventory AS
SELECT p.id AS product_id, p.sku, p.name, p.category, p.unit,
       p.purchase_price, p.selling_price, p.min_stock, p.is_active,
       COALESCE(pi.quantity, 0)                              AS ton_kho,
       COALESCE(pi.quantity, 0) * p.purchase_price            AS gia_tri_ton,
       COALESCE(pi.quantity, 0) <= p.min_stock                AS sap_het,
       pi.updated_at
FROM products p
LEFT JOIN product_inventory pi ON pi.product_id = p.id;

CREATE VIEW v_product_sales AS
SELECT
  (COALESCE(so.confirmed_at, so.created_at) AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  p.id   AS product_id,
  p.name,
  p.category,
  SUM(soi.quantity)                                   AS so_luong,
  SUM(soi.amount)                                     AS doanh_thu,
  SUM(soi.quantity * soi.unit_cost)                   AS gia_von,
  SUM(soi.amount - soi.quantity * soi.unit_cost)      AS lai_gop
FROM service_order_items soi
JOIN service_orders so ON so.id = soi.service_order_id
JOIN products p        ON p.id = soi.product_id
WHERE so.status = 'da_xac_nhan'
GROUP BY 1, 2, 3, 4;

CREATE VIEW v_staff_sales AS
SELECT
  (COALESCE(so.confirmed_at, so.created_at) AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  so.created_by AS user_id,
  pr.full_name,
  COUNT(DISTINCT so.id) AS so_don,
  SUM(so.total)         AS doanh_thu
FROM service_orders so
LEFT JOIN profiles pr ON pr.id = so.created_by
WHERE so.status = 'da_xac_nhan'
GROUP BY 1, 2, 3;

CREATE VIEW v_damaged_products AS
SELECT
  (it.created_at AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS ngay,
  p.id AS product_id, p.name,
  SUM(-it.quantity)                        AS so_luong_hong,
  SUM(-it.quantity * p.purchase_price)     AS gia_tri_hong
FROM inventory_transactions it
JOIN products p ON p.id = it.product_id
WHERE it.kind = 'hong'
GROUP BY 1, 2, 3;

-- ---------------------------------------------------------------------
-- 11.11 HOP DONG CAN CHU Y
-- ---------------------------------------------------------------------
CREATE VIEW v_contracts_attention AS
SELECT
  m.id, m.code, m.room_id, r.code AS room_code,
  m.customer_id, c.full_name, c.phone,
  m.start_date, m.end_date, m.rent_amount, m.due_day, m.status,
  (m.end_date - (app_now_vn())::DATE) AS con_lai_ngay,
  (SELECT COALESCE(SUM(v.con_lai), 0) FROM v_debts v WHERE v.contract_id = m.id) AS cong_no
FROM monthly_contracts m
JOIN rooms r     ON r.id = m.room_id
JOIN customers c ON c.id = m.customer_id
WHERE m.status IN ('hieu_luc','sap_het_han');

-- ---------------------------------------------------------------------
-- 11.12 CONG SUAT PHONG theo ngay (Module 01)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_occupancy(p_from DATE, p_to DATE)
RETURNS TABLE (ngay DATE, phong_co_khach INT, tong_phong INT, cong_suat NUMERIC)
LANGUAGE sql STABLE
SET search_path = public, pg_temp AS $$
  WITH ds AS (
    SELECT generate_series(p_from, p_to, INTERVAL '1 day')::DATE AS d
  ), tot AS (
    SELECT COUNT(*)::INT AS n FROM rooms WHERE is_active
  ), occ AS (
    SELECT ds.d,
           (SELECT COUNT(DISTINCT s.room_id)::INT
              FROM stays s
             WHERE (s.actual_in AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE <= ds.d
               AND (s.actual_out IS NULL
                    OR (s.actual_out AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE >= ds.d)
           ) AS co_khach
      FROM ds
  )
  SELECT occ.d,
         occ.co_khach,
         tot.n,
         CASE WHEN tot.n = 0 THEN 0
              ELSE ROUND(100.0 * occ.co_khach / tot.n, 1) END
    FROM occ CROSS JOIN tot
   ORDER BY occ.d;
$$;

-- ---------------------------------------------------------------------
-- 11.13 DUNG LUONG STORAGE — canh bao khi vuot 80% (V3 dong 73)
-- Supabase Free: 1 GB. Chi chu nha nghi xem duoc.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_storage_usage()
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, storage, pg_temp AS $$
DECLARE
  v_used  BIGINT := 0;
  v_quota BIGINT;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi xem duoc dung luong.'; END IF;

  SELECT COALESCE(SUM((metadata ->> 'size')::BIGINT), 0) INTO v_used
    FROM storage.objects;

  v_quota := COALESCE((setting('storage_quota_bytes') #>> '{}')::BIGINT, 1073741824);

  RETURN jsonb_build_object(
    'ok', true,
    'da_dung_bytes', v_used,
    'quota_bytes',   v_quota,
    'phan_tram',     ROUND(100.0 * v_used / GREATEST(v_quota, 1), 1),
    'canh_bao',      v_used >= v_quota * 0.8
  );
END;
$$;

-- ---------------------------------------------------------------------
-- 11.14 TONG QUAN DASHBOARD  (Module 01 — moi so tu du lieu that)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_dashboard(p_date DATE DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp AS $$
DECLARE
  v_day DATE := COALESCE(p_date, (app_now_vn())::DATE);
  v_ky  TEXT := to_char(v_day, 'YYYY-MM');
  v_out JSONB;
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Khong co quyen.'; END IF;

  -- ---- Phan VAN HANH: ca chu va nhan vien deu xem duoc ----
  v_out := jsonb_build_object(
    'ngay', v_day,
    'la_chu', is_owner(),

    'phong', (SELECT jsonb_build_object(
        'tong',          COUNT(*),
        'trong',         COUNT(*) FILTER (WHERE status = 'trong'),
        'dang_thue',     COUNT(*) FILTER (WHERE status = 'dang_thue'),
        'da_dat',        COUNT(*) FILTER (WHERE status = 'da_dat'),
        'dang_ve_sinh',  COUNT(*) FILTER (WHERE status = 'dang_ve_sinh'),
        'bao_tri',       COUNT(*) FILTER (WHERE status = 'bao_tri'))
      FROM rooms WHERE is_active),

    'van_hanh', jsonb_build_object(
      'nhan_phong_hom_nay', (SELECT COUNT(*) FROM stays
          WHERE (actual_in AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE = v_day),
      'tra_phong_hom_nay',  (SELECT COUNT(*) FROM stays
          WHERE (actual_out AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE = v_day),
      'dat_phong_7_ngay',   (SELECT COUNT(*) FROM bookings
          WHERE status IN ('cho_xac_nhan','da_xac_nhan')
            AND (expected_in AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE
                BETWEEN v_day AND v_day + 7)),

    'luu_tru', (SELECT jsonb_build_object(
        'tong_can_khai',   COUNT(*),
        'chua_khai',       COUNT(*) FILTER (WHERE declaration_status = 'chua_khai'),
        'cho_xac_nhan',    COUNT(*) FILTER (WHERE declaration_status = 'cho_xac_nhan'),
        'da_xac_nhan',     COUNT(*) FILTER (WHERE declaration_status = 'da_xac_nhan'),
        'qua_han',         COUNT(*) FILTER (WHERE qua_han),
        'thieu_thong_tin', COUNT(*) FILTER (WHERE NOT du_thong_tin
                                              AND declaration_status = 'chua_khai'))
      FROM v_residence_queue WHERE actual_out IS NULL),

    'hop_dong', (SELECT jsonb_build_object(
        'sap_het_han_7',  COUNT(*) FILTER (WHERE con_lai_ngay BETWEEN 0 AND 7),
        'sap_het_han_30', COUNT(*) FILTER (WHERE con_lai_ngay BETWEEN 0 AND 30),
        'co_cong_no',     COUNT(*) FILTER (WHERE cong_no > 0))
      FROM v_contracts_attention),

    'ton_kho_thap', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'san_pham', name, 'ton_kho', ton_kho, 'ton_toi_thieu', min_stock)), '[]'::JSONB)
      FROM v_inventory WHERE is_active AND sap_het),

    'backup_gan_nhat', (SELECT MAX(backup_date) FROM backup_logs
                         WHERE backup_status = 'thanh_cong')
  );

  -- ---- Phan TAI CHINH: chi chu nha nghi (Part 4 dong 126-127) ----
  IF is_owner() THEN
    v_out := v_out || jsonb_build_object(
      'hom_nay', jsonb_build_object(
        'doanh_thu_ghi_nhan',
          (SELECT COALESCE(doanh_thu_ghi_nhan, 0) FROM v_revenue_daily WHERE ngay = v_day),
        'thuc_thu',
          (SELECT COALESCE(thuc_thu, 0) FROM v_collections_daily WHERE ngay = v_day),
        'chi_phi',
          (SELECT COALESCE(SUM(amount), 0) FROM expenses WHERE spend_date = v_day),
        'dong_tien_rong',
          COALESCE((SELECT thuc_thu FROM v_collections_daily WHERE ngay = v_day), 0)
          - COALESCE((SELECT SUM(amount) FROM expenses WHERE spend_date = v_day), 0)),

      'thang', jsonb_build_object(
        'ky', v_ky,
        'doanh_thu_ghi_nhan',
          (SELECT COALESCE(doanh_thu_ghi_nhan, 0) FROM v_pnl_monthly WHERE ky = v_ky),
        'thuc_thu',
          (SELECT COALESCE(thuc_thu, 0) FROM v_pnl_monthly WHERE ky = v_ky),
        'chi_phi',
          (SELECT COALESCE(chi_phi, 0) FROM v_pnl_monthly WHERE ky = v_ky),
        'ket_qua_hoat_dong',
          (SELECT COALESCE(ket_qua_hoat_dong, 0) FROM v_pnl_monthly WHERE ky = v_ky)),

      'cong_no_tong', (SELECT COALESCE(SUM(con_lai), 0) FROM v_debts),
      'coc_dang_giu', (SELECT COALESCE(SUM(amount), 0) FROM v_deposits_held),
      'storage',      fn_storage_usage()
    );
  END IF;

  RETURN v_out;
END;
$$;

COMMENT ON FUNCTION fn_dashboard IS
  'Tong quan Module 01. Nhan vien chi nhan phan van hanh; '
  'KPI tai chinh va bao cao lai/lo chi tra ve cho chu nha nghi.';

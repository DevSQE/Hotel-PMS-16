-- =====================================================================
-- 15. ANH SAN PHAM (do uong / mini-bar)
-- Anh thuc te do chu chup, thu nho ~240px (vai KB/anh) nen gan nhu khong ton dung luong.
-- Bucket rieng tu; moi nguoi dang nhap xem duoc, chi chu moi them/sua/xoa.
-- Chay duoc nhieu lan (idempotent).
-- =====================================================================
ALTER TABLE products ADD COLUMN IF NOT EXISTS image_path TEXT;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('sanpham', 'sanpham', false, 524288,
        ARRAY['image/jpeg','image/jpg','image/png','image/webp'])
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS p_sanpham_read ON storage.objects;
CREATE POLICY p_sanpham_read ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'sanpham' AND is_staff_or_owner());

DROP POLICY IF EXISTS p_sanpham_insert ON storage.objects;
CREATE POLICY p_sanpham_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'sanpham' AND is_owner());

DROP POLICY IF EXISTS p_sanpham_update ON storage.objects;
CREATE POLICY p_sanpham_update ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'sanpham' AND is_owner());

DROP POLICY IF EXISTS p_sanpham_delete ON storage.objects;
CREATE POLICY p_sanpham_delete ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'sanpham' AND is_owner());

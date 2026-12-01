-- =====================================================================
-- Migration 13: SEED du lieu khoi tao
--
-- QUAN TRONG: moi gia khoi tao = 0. He thong SE CHAN check-in va hien
-- thong bao "chua cau hinh gia" cho den khi chu nhap bang gia that
-- (Master Prompt dong 437-438: khong tu bia gia).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 13.1 16 PHONG: P101-P104, P201-P204, P301-P304, P401-P404
-- Tang 1-2: phong doi | Tang 3-4: phong don (chu sua lai duoc)
-- ---------------------------------------------------------------------
INSERT INTO rooms (code, floor, room_type, max_guests, sort_order) VALUES
  ('P101', 1, 'doi', 2,  1), ('P102', 1, 'doi', 2,  2),
  ('P103', 1, 'doi', 2,  3), ('P104', 1, 'doi', 2,  4),
  ('P201', 2, 'doi', 2,  5), ('P202', 2, 'doi', 2,  6),
  ('P203', 2, 'doi', 2,  7), ('P204', 2, 'doi', 2,  8),
  ('P301', 3, 'don', 1,  9), ('P302', 3, 'don', 1, 10),
  ('P303', 3, 'don', 1, 11), ('P304', 3, 'don', 1, 12),
  ('P401', 4, 'don', 1, 13), ('P402', 4, 'don', 1, 14),
  ('P403', 4, 'don', 1, 15), ('P404', 4, 'don', 1, 16);

-- ---------------------------------------------------------------------
-- 13.2 BANG GIA — 2 loai phong x 5 loai thue = 10 ban ghi, gia = 0
-- ---------------------------------------------------------------------
INSERT INTO rate_plans (room_type, rental_type, version, config) VALUES
  ('don', 'gio', 1, '{"gia_gio_dau":0,"gia_gio_tiep":0,"so_gio_toi_thieu":1,
                      "buoc_tinh_phut":30,"an_han_phut":15,"phu_thu_qua_gio":0}'),
  ('doi', 'gio', 1, '{"gia_gio_dau":0,"gia_gio_tiep":0,"so_gio_toi_thieu":1,
                      "buoc_tinh_phut":30,"an_han_phut":15,"phu_thu_qua_gio":0}'),

  ('don', 'dem', 1, '{"gia":0,"gio_bat_dau":"22:00","gio_ket_thuc":"12:00",
                      "cho_tre_phut":30,"phu_thu_tre_moi_gio":0,
                      "quy_tac_vuot":"phu_thu_gio"}'),
  ('doi', 'dem', 1, '{"gia":0,"gio_bat_dau":"22:00","gio_ket_thuc":"12:00",
                      "cho_tre_phut":30,"phu_thu_tre_moi_gio":0,
                      "quy_tac_vuot":"phu_thu_gio"}'),

  ('don', 'ngay', 1, '{"gia":0,
                       "cho_tre_phut":30,"phi_tra_tre_moi_gio":0,
                       "chinh_sach_tra_som":"khong_hoan"}'),
  ('doi', 'ngay', 1, '{"gia":0,
                       "cho_tre_phut":30,"phi_tra_tre_moi_gio":0,
                       "chinh_sach_tra_som":"khong_hoan"}'),

  ('don', 'dai_ngay', 1, '{"gia_moi_ngay":0,"so_ngay_toi_thieu":2,
                           "gio_nhan":"14:00","gio_tra":"12:00","cho_tre_phut":30,
                           "phi_tra_tre_moi_gio":0,
                           "bac_giam_gia":[{"tu_ngay":3,"giam_phan_tram":0},
                                           {"tu_ngay":7,"giam_phan_tram":0}]}'),
  ('doi', 'dai_ngay', 1, '{"gia_moi_ngay":0,"so_ngay_toi_thieu":2,
                           "gio_nhan":"14:00","gio_tra":"12:00","cho_tre_phut":30,
                           "phi_tra_tre_moi_gio":0,
                           "bac_giam_gia":[{"tu_ngay":3,"giam_phan_tram":0},
                                           {"tu_ngay":7,"giam_phan_tram":0}]}'),

  ('don', 'thang', 1, '{"gia":0,"ky_thanh_toan":"thang","ngay_den_han":5,
                        "so_thang_coc":1,"phi_tre_han_moi_ngay":0,
                        "chinh_sach_cham_dut_som":"mat_coc","tu_dong_gia_han":false}'),
  ('doi', 'thang', 1, '{"gia":0,"ky_thanh_toan":"thang","ngay_den_han":5,
                        "so_thang_coc":1,"phi_tre_han_moi_ngay":0,
                        "chinh_sach_cham_dut_som":"mat_coc","tu_dong_gia_han":false}');

-- ---------------------------------------------------------------------
-- 13.3 PHU THU
-- ---------------------------------------------------------------------
INSERT INTO surcharges (code, name, kind, unit_price, unit) VALUES
  ('khach_them', 'Phu thu khach vuot so luong', 'khach_them', 0, 'dem'),
  ('giat_ui',    'Giat ui',                      'dich_vu',    0, 'lan'),
  ('don_phong',  'Don phong them',               'dich_vu',    0, 'lan');

-- ---------------------------------------------------------------------
-- 13.4 CAU HINH HE THONG
-- ---------------------------------------------------------------------
INSERT INTO settings (key, value, label) VALUES
  -- Thong tin nha nghi (in tren hoa don)
  ('hotel_name',     '"Nha nghi"',  'Ten nha nghi'),
  ('hotel_address',  '""',          'Dia chi'),
  ('hotel_phone',    '""',          'Dien thoai'),
  ('hotel_tax_code', '""',          'Ma so thue (neu co)'),

  -- Tai khoan nhan tien (sinh ma VietQR ngay tren may, khong goi API)
  ('bank_code',           '""', 'Ma ngan hang VietQR, vd VCB, TCB, MB'),
  ('bank_account_number', '""', 'So tai khoan'),
  ('bank_account_name',   '""', 'Ten chu tai khoan'),

  -- Han muc giam gia cua nhan vien (Part 4 dong 130)
  ('staff_max_discount_percent', '0', 'Nhan vien giam toi da bao nhieu phan tram'),
  ('staff_max_discount_amount',  '0', 'Nhan vien giam toi da bao nhieu dong'),

  -- Han chot khai bao luu tru — SUA DUOC khi quy dinh thay doi (V3 dong 325-327)
  ('deadline_vn_cutoff_time',  '"23:00"', 'Khach VN: han chot trong ngay den'),
  ('deadline_vn_next_morning', '"08:00"', 'Khach VN den sau gio tren: han chot sang hom sau'),
  ('deadline_foreign_hours',   '12',      'Khach nuoc ngoai: so gio ke tu khi den (vung sau vung xa co the dat 24)'),
  ('police_portal_url', '"https://tbltkbtt.bocongan.gov.vn/"',
     'Cong khai bao luu tru / tam tru cua Bo Cong an'),

  -- Hop dong & kho
  ('contract_expiring_days', '30',    'Canh bao hop dong sap het han truoc bao nhieu ngay'),
  ('allow_negative_stock',   'false', 'Cho phep ton kho am'),

  -- Free-tier & backup (V3 muc 2)
  ('storage_quota_bytes',    '1073741824', 'Quota Supabase Storage (1 GB ban mien phi)'),
  ('document_retention_days','365',        'So ngay luu anh CCCD truoc khi den han xoa'),
  ('backup_reminder_days',   '7',          'Nhac xuat backup sau bao nhieu ngay'),

  -- Khach le (ban do uong cho nguoi khong luu tru) — dien sau khi seed
  ('walkin_customer_id', 'null', 'Ma khach le dung cho don do uong tra ngay');

-- ---------------------------------------------------------------------
-- 13.5 KHACH LE — dung cho don do uong tra ngay khong gan phong
-- ---------------------------------------------------------------------
DO $$
DECLARE v_id BIGINT;
BEGIN
  INSERT INTO customers (full_name, note)
  VALUES ('Khach le', 'Ban ghi he thong, dung cho don do uong tra ngay. Khong xoa.')
  RETURNING id INTO v_id;

  UPDATE settings SET value = to_jsonb(v_id) WHERE key = 'walkin_customer_id';
END $$;

-- ---------------------------------------------------------------------
-- 13.6 7 MAU TIN ZALO  (V3 muc 3A)
-- TUYET DOI khong chua anh CCCD hay so giay to (V3 dong 519).
-- ---------------------------------------------------------------------
INSERT INTO message_templates (message_type, template_name, template_content) VALUES
('xac_nhan_dat_phong', 'Xac nhan dat phong',
'Xin chao {ten_khach},

{ten_nha_nghi} xac nhan thong tin dat phong:

Phong: {so_phong}
Ngay nhan: {ngay_nhan}
Gio nhan: {gio_nhan}
Ngay tra: {ngay_tra}
Gio tra: {gio_tra}
Gia thue du kien: {so_tien}
Tien coc: {tien_coc}

Cam on quy khach!
Lien he: {sdt_nha_nghi}'),

('nhac_dat_phong', 'Nhac dat phong',
'Xin chao {ten_khach},

{ten_nha_nghi} xin nhac lich dat phong cua quy khach:

Phong: {so_phong}
Ngay nhan: {ngay_nhan} luc {gio_nhan}

Neu can thay doi, quy khach vui long phan hoi giup.
Lien he: {sdt_nha_nghi}'),

('xac_nhan_nhan_phong', 'Xac nhan nhan phong',
'Xin chao {ten_khach},

Quy khach da nhan phong {so_phong} luc {gio_nhan} ngay {ngay_nhan}.
Gio tra phong du kien: {gio_tra} ngay {ngay_tra}.

Chuc quy khach nghi ngoi thoai mai!
Lien he: {sdt_nha_nghi}'),

('nhac_tra_phong', 'Nhac tra phong',
'Xin chao {ten_khach},

{ten_nha_nghi} xin nhac gio tra phong {so_phong}: {gio_tra} ngay {ngay_tra}.

Neu quy khach muon o them, vui long cho chung toi biet som.
Cam on quy khach!'),

('nhac_tien_thue_thang', 'Nhac tien thue thang',
'Xin chao {ten_khach},

{ten_nha_nghi} xin thong bao tien thue phong {so_phong} ky {ky}:

So tien: {so_tien}
Han thanh toan: {ngay_den_han}

Cam on quy khach!
Lien he: {sdt_nha_nghi}'),

('nhac_qua_han', 'Nhac thanh toan qua han',
'Xin chao {ten_khach},

Phong {so_phong} con khoan chua thanh toan:

So tien con lai: {con_lai}
Han thanh toan: {ngay_den_han}

Quy khach vui long thanh toan giup chung toi. Xin cam on!
Lien he: {sdt_nha_nghi}'),

('nhac_het_han_hop_dong', 'Nhac het han hop dong',
'Xin chao {ten_khach},

Hop dong thue phong {so_phong} se het han ngay {ngay_het_han}.

Quy khach vui long cho biet co tiep tuc gia han khong, de chung toi sap xep.
Cam on quy khach!
Lien he: {sdt_nha_nghi}');

-- ---------------------------------------------------------------------
-- 13.7 DANH MUC DO UONG khoi tao — gia = 0, chu nhap gia truoc khi ban
-- ---------------------------------------------------------------------
INSERT INTO products (name, category, unit, purchase_price, selling_price, min_stock) VALUES
  ('Nuoc suoi 500ml',   'nuoc_suoi', 'chai', 0, 0, 24),
  ('Nuoc suoi 1.5L',    'nuoc_suoi', 'chai', 0, 0, 12),
  ('Coca Cola 330ml',   'nuoc_ngot', 'lon',  0, 0, 12),
  ('Pepsi 330ml',       'nuoc_ngot', 'lon',  0, 0, 12),
  ('Red Bull',          'tang_luc',  'lon',  0, 0, 12),
  ('Tra xanh khong do', 'tra',       'chai', 0, 0, 12),
  ('Ca phe sua lon',    'ca_phe',    'lon',  0, 0, 12),
  ('Mi ly',             'mi_snack',  'hop',  0, 0, 10);

-- ---------------------------------------------------------------------
-- 13.8 REALTIME — so do phong dong bo tuc thi giua cac may (dong 232)
-- ---------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE rooms;
    ALTER PUBLICATION supabase_realtime ADD TABLE stays;
    ALTER PUBLICATION supabase_realtime ADD TABLE bookings;
    ALTER PUBLICATION supabase_realtime ADD TABLE service_orders;
    ALTER PUBLICATION supabase_realtime ADD TABLE residence_declarations;
  END IF;
END $$;

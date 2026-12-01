# MINI HOTEL PMS 16 — Tầng Database

Phiên bản: V3 · 13 file migration · ~4.100 dòng SQL
Nền tảng: **Supabase PostgreSQL** (bản miễn phí)

---

## 1. Có gì trong này

| Nhóm | Nội dung |
|---|---|
| 30 bảng | Phòng, giá, khách, CCCD, đặt phòng, lưu trú, khai báo công an, thuê tháng, hoá đơn, thanh toán, cọc, chi phí, mini-bar, mẫu tin Zalo, backup, audit |
| 12 ENUM | Trạng thái phòng / đặt phòng / hoá đơn / khai báo… |
| 46 hàm | Pricing engine + toàn bộ RPC giao dịch |
| 14 view | Sơ đồ phòng, công nợ, doanh thu, lãi/lỗ, tồn kho |
| RLS | Bật trên **mọi** bảng, phân quyền chủ / nhân viên |
| 3 bucket | `cccd`, `luutru`, `chungtu` — tất cả **private** |

### Những bảo đảm được cài ở tầng database

Đây là các ràng buộc **không thể lách từ phía frontend**:

- **Không trùng phòng** — `EXCLUDE USING gist` trên `bookings`. Hợp đồng thuê tháng cũng sinh một booking nên dùng chung đúng ràng buộc này.
- **Không trả phòng 2 lần** — unique index `(room_id) WHERE actual_out IS NULL`.
- **Không xuất hoá đơn trùng** — unique index trên `(stay_id)` và `(contract_id, period)`.
- **Không xoá được thanh toán** — trigger chặn `DELETE`/`UPDATE`; sửa sai phải dùng bút toán đảo.
- **Không xoá được hoá đơn đã chốt** — trigger chặn; chỉ huỷ có lý do.
- **Audit log và sổ kho chỉ ghi thêm** — trigger chặn sửa/xoá.
- **Giảm giá phải có lý do và người duyệt** — `CHECK` constraint, không phải validate ở UI.
- **Không lưu ảnh hộ chiếu** — `CHECK (document_type = 'cccd')`.
- **Khách VN ↔ thông báo lưu trú, khách nước ngoài ↔ khai báo tạm trú** — `CHECK` constraint chéo.

### Tiền và thời gian

- Tiền: `BIGINT`, đơn vị **đồng**. Không có số thực ở bất kỳ đâu.
- Thời gian: `TIMESTAMPTZ`, lưu UTC, mọi phép tính quy về `Asia/Ho_Chi_Minh`.

---

## 2. Triển khai

### Bước 1 — Tạo project Supabase

1. Vào supabase.com → **New project** → chọn region **Southeast Asia (Singapore)**.
2. Lưu lại mật khẩu database. Mất là phải tạo lại project.
3. Ghi lại `Project URL` và `anon key` (Settings → API).

### Bước 2 — Chạy migration

**Cách A — Supabase CLI (khuyến nghị):**

```bash
npm install -g supabase
supabase link --project-ref <project-ref>
supabase db push
```

**Cách B — SQL Editor trên web:**

Mở SQL Editor, dán và chạy **lần lượt theo đúng thứ tự số**:

```
20261122000001_extensions_types.sql
20261122000002_core.sql
20261122000003_operations.sql
20261122000004_finance.sql
20261122000005_minibar.sql
20261122000006_support.sql
20261122000007_pricing_engine.sql
20261122000008_rpc_operations.sql
20261122000009_rpc_finance.sql
20261122000010_rpc_minibar.sql
20261122000011_views_reports.sql
20261122000012_rls.sql
20261122000013_seed.sql
```

Thứ tự quan trọng — file sau phụ thuộc file trước.

### Bước 3 — Tạo tài khoản chủ

1. Supabase → **Authentication → Users → Add user**, nhập email + mật khẩu của bạn.
2. Đăng nhập vào app bằng tài khoản đó (hoặc dùng SQL Editor với JWT của bạn), rồi gọi:

```sql
SELECT fn_bootstrap_owner('chu', 'Nguyễn Văn A');
```

Hàm này **chỉ chạy được một lần duy nhất**, khi bảng `profiles` còn trống. Sau đó mọi tài khoản mới do chủ tạo.

### Bước 4 — Tạo tài khoản nhân viên

1. Authentication → Add user (email + mật khẩu cho nhân viên).
2. Chạy, thay `<uuid>` bằng id user vừa tạo:

```sql
INSERT INTO profiles (id, username, full_name, role, can_view_identity)
VALUES ('<uuid>', 'letan1', 'Trần Thị B', 'staff', true);
```

`can_view_identity = true` cho phép nhân viên xem CCCD để làm thủ tục lưu trú. Đặt `false` nếu bạn không muốn.

### Bước 5 — Nhập bảng giá (BẮT BUỘC)

Hệ thống seed giá = 0 và **chặn check-in** cho đến khi có giá thật. Đây là chủ ý, không phải lỗi.

```sql
-- Ví dụ: phòng đôi, theo giờ
SELECT fn_update_rate_plan('doi', 'gio', '{
  "gia_gio_dau": 120000,
  "gia_gio_tiep": 40000,
  "so_gio_toi_thieu": 1,
  "buoc_tinh_phut": 30,
  "an_han_phut": 15,
  "phu_thu_qua_gio": 0
}'::jsonb);

-- Ví dụ: phòng đôi, qua đêm
SELECT fn_update_rate_plan('doi', 'dem', '{
  "gia": 250000,
  "gio_bat_dau": "22:00",
  "gio_ket_thuc": "12:00",
  "cho_tre_phut": 30,
  "phu_thu_tre_moi_gio": 30000,
  "quy_tac_vuot": "phu_thu_gio"
}'::jsonb);
```

Cần 10 lần gọi: 2 loại phòng × 5 loại thuê. Trang Cài đặt trong app sẽ làm việc này bằng giao diện.

**Mỗi lần sửa giá tạo một version mới.** Hoá đơn đã chốt dùng bản giá đã đóng băng nên không bao giờ bị thay đổi.

### Bước 6 — Thông tin nhà nghỉ & hạn mức

```sql
UPDATE settings SET value = '"Nhà nghỉ Hương Giang"' WHERE key = 'hotel_name';
UPDATE settings SET value = '"123 Lê Lợi, ..."'       WHERE key = 'hotel_address';
UPDATE settings SET value = '"0912345678"'            WHERE key = 'hotel_phone';

-- Sinh mã VietQR ngay trên máy, không gọi API, không mất phí
UPDATE settings SET value = '"VCB"'                WHERE key = 'bank_code';
UPDATE settings SET value = '"1234567890"'         WHERE key = 'bank_account_number';
UPDATE settings SET value = '"NGUYEN VAN A"'       WHERE key = 'bank_account_name';

-- Hạn mức giảm giá của nhân viên
UPDATE settings SET value = '5'      WHERE key = 'staff_max_discount_percent';
UPDATE settings SET value = '50000'  WHERE key = 'staff_max_discount_amount';
```

---

## 3. Hàm chính

### Pricing engine

```sql
-- Xem trước giá, không ghi gì vào database
SELECT fn_calc_price(
  1,                    -- room_id
  'dem',                -- loại thuê
  now(),                -- giờ nhận
  now() + interval '14 hours',
  2                     -- số khách
);
```

Trả về bảng kê từng dòng + `subtotal`, hoặc `{"ok": false, "error": "CHUA_CAU_HINH_GIA"}`.

### Vận hành

| Hàm | Việc |
|---|---|
| `fn_create_booking` | Đặt phòng, kiểm tra trùng + bảo trì + có giá chưa |
| `fn_cancel_booking` | Huỷ / no-show, giải phóng phòng |
| `fn_checkin` | Nhận phòng, tạo người ở + **phiếu khai báo lưu trú cho từng người** |
| `fn_checkout` | Tính tiền, gộp đồ uống, trừ cọc, chốt hoá đơn, chuyển phòng sang dọn |
| `fn_move_room` / `fn_extend_stay` | Đổi phòng / gia hạn |
| `fn_add_occupant` | Thêm người ở giữa kỳ |
| `fn_update_declaration` | Cập nhật sau khi khai trên cổng Công an |
| `fn_set_room_status` | Đổi trạng thái phòng (bảo trì: chỉ chủ) |

### Tài chính

| Hàm | Việc |
|---|---|
| `fn_record_payment` | Thu tiền, chặn thu quá số còn lại |
| `fn_confirm_bank_payment` | Xác nhận đã nhận chuyển khoản |
| `fn_reverse_payment` | Bút toán đảo (chỉ chủ) |
| `fn_void_invoice` | Huỷ hoá đơn, trả cọc về trạng thái đang giữ (chỉ chủ) |
| `fn_close_monthly_invoice` | Chốt hoá đơn tháng: tiền thuê + điện + nước + phí khác |

### Mini-bar

| Hàm | Việc |
|---|---|
| `fn_stock_transaction` | Nhập kho / hàng hỏng / kiểm kê (chỉ chủ) |
| `fn_create_service_order` | Tạo đơn đồ uống (chưa trừ kho) |
| `fn_confirm_service_order` | Xác nhận → trừ kho trong transaction |
| `fn_cancel_service_order` | Huỷ → hoàn kho |

### Báo cáo (chỉ chủ)

`fn_dashboard` · `fn_report_revenue` · `fn_report_pnl` · `fn_report_minibar` · `fn_occupancy` · `fn_storage_usage`

`fn_dashboard` tự nhận biết vai trò: nhân viên chỉ nhận phần vận hành, không có KPI tài chính.

---

## 4. Những điều cần nhớ

### Backup — Supabase Free KHÔNG có backup tự động

Đây là rủi ro thật, không phải cảnh báo hình thức. Nếu mất dữ liệu là mất thật.

Bảng `backup_logs` ghi nhật ký; app sẽ có nút xuất tay + nhắc lịch theo `backup_reminder_days` (mặc định 7 ngày). **Hãy xuất và lưu ra chỗ khác** — Google Drive, USB, máy tính.

**File backup không chứa ảnh CCCD / ảnh giấy tờ** (chỉ dữ liệu). Ảnh CCCD cũ xoá bằng nút *Xoá ảnh CCCD cũ (6 tháng / 1 năm)* trong Cài đặt — xoá xong không khôi phục được.

Và hãy **thử phục hồi một lần** để biết file backup dùng được. Backup chưa thử phục hồi thì chưa phải backup.

### Dung lượng Storage — 1 GB

`fn_storage_usage()` cảnh báo khi vượt 80%. Ảnh CCCD nén còn ~100KB và gắn theo khách (khách quen không upload lại) nên 1 GB đủ vài năm. Khi gần hết: xoá theo chính sách `document_retention_days`, hoặc chuyển ảnh sang Cloudflare R2.

### Khai báo lưu trú — app KHÔNG tự gửi

Ứng dụng chuẩn bị dữ liệu, theo dõi hạn chót, lưu mã xác nhận. **Nhân viên vẫn phải tự nhập** trên https://tbltkbtt.bocongan.gov.vn/ hoặc VNeID.

Hạn chót nằm trong `settings`, không hardcode:

| Khách | Hạn chót mặc định |
|---|---|
| Việt Nam | Trước 23:00 ngày đến. Đến sau 23:00 → trước 08:00 hôm sau |
| Nước ngoài | Trong 12 giờ kể từ khi đến (đặt 24 cho vùng sâu vùng xa) |

Quy định đổi thì sửa `settings`, không cần sửa code.

### Zalo — app KHÔNG tự gửi tin

Soạn sẵn nội dung → Copy / Chia sẻ qua thiết bị / Mở Zalo. Người dùng tự chọn người nhận và gửi. `message_share_logs` chỉ ghi "đã soạn" và "người dùng tự đánh dấu đã gửi" — không bao giờ khẳng định Zalo đã gửi thành công.

---

## 5. Chưa làm

- Frontend React + Vite (giai đoạn tiếp theo)
- Giao diện cấu hình giá, sơ đồ phòng, check-in/out, lưu trú, mini-bar, báo cáo
- Xuất Excel/PDF trên máy khách
- PWA
- 25 test nghiệm thu

# Hotel-PMS-16 — Mini Hotel PMS (16 phòng)

Hệ thống quản lý nhà nghỉ 16 phòng: tiếng Việt, VND, múi giờ Asia/Ho_Chi_Minh. Chi phí 0 USD/tháng (Cloudflare Pages + Supabase Free).

## Cấu trúc
- `streamlit_app.py`, `app/` — ứng dụng Python (Streamlit). Có Supabase thì gọi các hàm SQL (giá/kho/hoá đơn nằm ở database); chưa có thì chạy demo với dữ liệu mẫu (`app/demo_store.py`, `app/pricing.py`).
- `supabase/migrations/` — 17 file SQL (chưa chạy thử trên Postgres thật) + `README-DATABASE.md`
- `tests/` — kiểm tra logic Python (`python -m pytest tests`)
- `docs/HUONG-DAN-TRIEN-KHAI.md` — các bước tạo Supabase và deploy
- `desktop/`, `demo/` — bản HTML mẫu (dữ liệu giả trong trình duyệt), dùng làm tham chiếu giao diện và quy tắc

## Lưu ý
- Dữ liệu trong demo là dữ liệu mẫu; bản thật cần nối Supabase theo bộ SQL.
- Ứng dụng không tự gửi khai báo lưu trú lên cổng Công an.
- Chưa có file cài `.exe` (cần đóng gói Electron trên máy Windows).

## Triển khai
Xem `docs/HUONG-DAN-TRIEN-KHAI.md`.

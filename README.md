# Hotel-PMS-16 — Mini Hotel PMS (16 phòng)

Hệ thống quản lý nhà nghỉ 16 phòng: tiếng Việt, VND, múi giờ Asia/Ho_Chi_Minh. Chi phí 0 USD/tháng (Cloudflare Pages + Supabase Free).

## Cấu trúc
- `desktop/` — giao diện Windows (HTML một file, bọc được trong Electron)
  - `index.html`: bản đã ghép, mở thẳng bằng trình duyệt để chạy thử (dữ liệu mẫu trong bộ nhớ)
  - `layer1..5.js`, `desktop.css`, `shell.html`: mã nguồn từng lớp giao diện
  - `build.py`: ghép `demo/index.html` + các lớp thành `app.html` (`python3 desktop/build.py`)
- `demo/index.html` — bản demo di động, chứa toàn bộ logic nghiệp vụ (tính giá, kho, hoá đơn, CCCD…)
- `supabase/migrations/` — 17 file SQL (chưa chạy thử trên Postgres thật) + `README-DATABASE.md`

## Lưu ý
- Dữ liệu trong demo là dữ liệu mẫu; bản thật cần nối Supabase theo bộ SQL.
- Ứng dụng không tự gửi khai báo lưu trú lên cổng Công an.
- Chưa có file cài `.exe` (cần đóng gói Electron trên máy Windows).

## Triển khai (miễn phí)
`streamlit_app.py` nạp `desktop/index.html` để chạy trên Streamlit Community Cloud (Main file path = `streamlit_app.py`, branch `main`). Giao diện vẫn là HTML/JavaScript. Cách khác:
- Cloudflare Pages: kết nối repo, Framework preset = None, Build command để trống, **Build output directory = `desktop`**.

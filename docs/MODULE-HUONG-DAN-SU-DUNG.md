# Module Hướng dẫn sử dụng

## File
- `app/help_content.py` — nội dung gốc (34 bài, 18 nhóm A–R, 10 FAQ, bản đồ màn hình → bài).
- `app/help_store.py` — nạp bài, lọc theo vai trò, tìm kiếm không phân biệt dấu, bài liên quan.
- `app/pages_help.py` — Help Center, nút ❓ Hướng dẫn theo màn hình, quản trị bài (chỉ Chủ).
- `supabase/migrations/20261204000018_help_center.sql` — 6 bảng `help_*`, RLS, RPC `fn_help_list`, `fn_help_save_article`, `fn_help_mark_progress`.
- `streamlit_app.py` (thêm mục menu + nút ❓), `app/demo_store.py` (RPC hướng dẫn cho chế độ demo), `tests/test_help.py`.

## Cách hoạt động
Bản gốc nằm trong code. Khi Chủ sửa/tạo/ẩn bài, bản sửa lưu vào bảng `help_articles` + `help_article_steps` và ghi đè bản gốc theo `slug`; mỗi lần lưu tự tăng phiên bản. Nhân viên chỉ nhận bài đã xuất bản dành cho "Chủ và Nhân viên" (RLS ở database + lọc ở ứng dụng).

## Kiểm thử thủ công
1. Vào bằng **Chủ**: mở mục *Hướng dẫn sử dụng* → thấy 5 thẻ (kèm *Quản trị bài*). Tìm "tra phong", "khach gia han", "huy booking", "sai ton kho".
2. Mở *Nhận phòng* → bấm ❓ Hướng dẫn → đúng bài Nhận phòng; "Mở bài đầy đủ" nhảy sang bài đó.
3. *Quản trị bài* → sửa tiêu đề một bài → Lưu → phiên bản tăng; đặt "Ẩn".
4. Đăng xuất, vào bằng **Nhân viên**: không thấy thẻ Quản trị, không thấy bài chỉ-Chủ (bảng giá, thêm phòng…), không thấy bài vừa ẩn.
5. Chạy `pytest` (32 test) — gồm kiểm tra liên kết, nhãn nút khớp giao diện, phân quyền, tìm kiếm.
6. Với Supabase thật: chạy migration 18, đăng nhập Nhân viên và thử `select * from help_articles` → chỉ thấy bài được phép; gọi `fn_help_save_article` → lỗi quyền.

## Chưa làm / hạn chế
- Ảnh chụp màn hình minh hoạ: **chưa có** (không chụp được giao diện Streamlit thật trong môi trường này, và không dùng ảnh giả). Bảng `help_article_media` đã có sẵn nhưng giao diện chưa tải ảnh.
- SQL migration 18 **chưa chạy trên PostgreSQL thật**; RLS mới được kiểm tra bằng đọc code và test cấu trúc.
- Tác vụ của các nhóm C, G, H, L, M, N, O, P, Q và nhiều tác vụ nhóm B, D, F, I, J chưa có trong phần mềm nên bài tương ứng ghi **"Chưa được triển khai"**.
- FAQ và bài đã viết chưa sửa được từng FAQ trong giao diện quản trị (chỉ sửa bài).

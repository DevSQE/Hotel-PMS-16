# Hướng dẫn triển khai

## Chạy bản demo (không cần Supabase)
Nếu **không** khai báo Secrets, app tự chạy ở chế độ demo: bắt đầu **trống** (chỉ có 16 phòng, bảng giá và danh mục đồ uống, không có khách hay hoá đơn giả), dữ liệu bạn nhập nằm trong bộ nhớ, bấm "Vào bằng Chủ" hoặc "Vào bằng Nhân viên" là dùng được. Tải lại trang thì dữ liệu bạn nhập bị xoá.
- Streamlit Cloud: Repository `DevSQE/Hotel-PMS-16`, Branch `python-streamlit`, Main file path `streamlit_app.py`, để trống Secrets.
- Trên máy: `pip install -r requirements.txt && streamlit run streamlit_app.py`

## Chạy thật với Supabase (0 đồng/tháng)

## 1. Tạo database trên Supabase
1. Tạo project miễn phí tại supabase.com.
2. Vào **SQL Editor**, chạy lần lượt 17 file trong `supabase/migrations/` theo thứ tự số (000001 → 000017). Mỗi file chạy một lần.
3. Vào **Authentication → Users → Add user**, tạo tài khoản chủ (email + mật khẩu, tick "Auto Confirm User"). Sao chép UUID của user đó.
4. Trong SQL Editor chạy (thay UUID, tên đăng nhập, họ tên):
   ```sql
   INSERT INTO profiles (id, username, full_name, role, can_view_identity, can_export_identity)
   VALUES ('UUID-CUA-CHU', 'chu', 'Nguyễn Văn A', 'owner', true, true);
   ```
5. Nhân viên: tạo user tương tự, nhưng `role = 'staff'` và để `can_view_identity = false`.
6. Vào **Settings → API**, chép **Project URL** và **anon public key**. Không dùng `service_role` key.

## 2. Chạy thử trên máy
```
pip install -r requirements.txt
cp .streamlit/secrets.toml.example .streamlit/secrets.toml   # điền url + anon_key
streamlit run streamlit_app.py
```

## 3. Đưa lên Streamlit Community Cloud
- Repository `DevSQE/Hotel-PMS-16`, Branch `python-streamlit` (hoặc `main` sau khi gộp), Main file path `streamlit_app.py`.
- Trong **Advanced settings → Secrets** dán:
  ```
  [supabase]
  url = "https://xxxx.supabase.co"
  anon_key = "..."
  ```

## Phạm vi hiện tại
Đã có: đăng nhập, tổng quan, sơ đồ phòng, nhận phòng, trả phòng + thanh toán, bán đồ uống.
Chưa có (còn trong bản HTML mẫu ở `desktop/`): đặt phòng, khách hàng, khai báo lưu trú, bảng giá, thuê tháng, hoá đơn, thu chi, báo cáo, người dùng, cài đặt, sao lưu.


## Website mới nguyên

Bản demo không có dữ liệu giả: 16 phòng đều trống, bảng giá = 0, chưa có đồ uống. Vào bằng **Chủ**, mở mục **Thiết lập** để nhập bảng giá, thêm đồ uống và nhập kho, đổi tên/thêm phòng. Dữ liệu demo nằm trong phiên trình duyệt nên mất khi tải lại trang.

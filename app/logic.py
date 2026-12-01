"""Quy tắc phía giao diện. Giá, kho, hoá đơn do database tính (fn_calc_price, fn_checkout…)."""
from __future__ import annotations

from datetime import datetime, timedelta

from .fmt import VN

ROOM_STATUS = {"trong": "Trống", "dang_thue": "Đang thuê", "da_dat": "Đã đặt",
               "dang_ve_sinh": "Đang dọn", "bao_tri": "Bảo trì"}
RENTAL = {"gio": "Theo giờ", "dem": "Qua đêm", "ngay": "Theo ngày",
          "dai_ngay": "Dài ngày", "thang": "Theo tháng"}
ROOM_TYPE = {"doi": "Phòng đôi", "don": "Phòng đơn"}
PAY_METHOD = {"tien_mat": "Tiền mặt", "chuyen_khoan": "Chuyển khoản", "qr": "Quét QR"}

# Chỉ là gợi ý mặc định cho ô nhập; nhân viên sửa được. Không phải bảng giá.
DEFAULT_END_HOUR = 12


def at(day: datetime, hour: int, minute: int = 0) -> datetime:
    return day.replace(hour=hour, minute=minute, second=0, microsecond=0)


def default_expected_out(rental: str, now: datetime, days: int = 1, hours: int = 2) -> datetime:
    """Giờ trả dự kiến gợi ý theo loại thuê (nhân viên chỉnh lại được)."""
    now = now.astimezone(VN)
    if rental == "gio":
        return now + timedelta(hours=max(hours, 1))
    if rental == "dem":
        today_noon = at(now, DEFAULT_END_HOUR)
        return today_noon if now.hour < DEFAULT_END_HOUR else at(now + timedelta(days=1), DEFAULT_END_HOUR)
    if rental == "ngay":
        return at(now + timedelta(days=max(days, 1)), DEFAULT_END_HOUR)
    if rental == "dai_ngay":
        return at(now + timedelta(days=max(days, 2)), DEFAULT_END_HOUR)
    if rental == "thang":
        return at(now + timedelta(days=30), DEFAULT_END_HOUR)
    raise ValueError(f"Loại thuê không hợp lệ: {rental}")


def validate_checkin(*, now: datetime, expected_out: datetime, guests: int, max_guests: int,
                     customer_id) -> tuple[list[str], list[str]]:
    """Kiểm tra nhanh trước khi gọi fn_checkin (database vẫn kiểm tra lại).

    Trả về (lỗi chặn, cảnh báo). Vượt số khách tối đa chỉ cảnh báo vì sẽ bị phụ thu.
    """
    errors, warnings = [], []
    if not customer_id:
        errors.append("Chọn hoặc thêm khách.")
    if expected_out <= now:
        errors.append("Giờ trả dự kiến phải sau giờ nhận phòng.")
    if guests < 1:
        errors.append("Số khách tối thiểu là 1.")
    if guests > max_guests:
        warnings.append(f"Phòng tối đa {max_guests} khách, khách vượt sẽ bị phụ thu.")
    return errors, warnings


def validate_discount(discount: int, subtotal: int, *, is_owner: bool, max_pct: float | None = None,
                      max_amount: int | None = None) -> str | None:
    """Giảm giá không âm, không vượt tổng. Nhân viên bị giới hạn theo hạn mức (nếu có)."""
    if discount < 0:
        return "Giảm giá không được âm."
    if discount > subtotal:
        return "Giảm giá không được lớn hơn tổng tiền."
    if not is_owner:
        if max_amount is not None and discount > max_amount:
            return "Vượt hạn mức giảm giá tối đa của nhân viên."
        if max_pct is not None and subtotal and discount * 100 > subtotal * max_pct:
            return "Vượt hạn mức phần trăm giảm giá của nhân viên."
    return None


def price_lines(price: dict) -> list[dict]:
    """Chuẩn hoá kết quả fn_calc_price thành các dòng hiển thị."""
    rows = []
    for it in price.get("items", []) or []:
        rows.append({"Khoản mục": it.get("description", ""), "SL": it.get("quantity", 1),
                     "Đơn giá": int(it.get("unit_price", 0)), "Thành tiền": int(it.get("amount", 0))})
    return rows

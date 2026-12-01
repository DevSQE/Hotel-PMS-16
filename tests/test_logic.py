from datetime import datetime, time, timedelta, date

import pytest

from app.fmt import VN, combine, dt, dtm, hm, parse_ts, to_iso, vnd
from app.logic import default_expected_out, price_lines, validate_checkin, validate_discount


def T(d, h=0, m=0):
    return datetime(2026, 11, d, h, m, tzinfo=VN)


def test_vnd_format():
    assert vnd(0) == "0 đ"
    assert vnd(1234567) == "1.234.567 đ"
    assert vnd(-1000) == "−1.000 đ"
    assert vnd(None) == "0 đ"


def test_timestamps_convert_to_vietnam_time():
    assert hm("2026-11-22T15:00:00+00:00") == "22:00"          # UTC+7
    assert dt("2026-11-22T20:00:00+00:00") == "23/11/2026"      # qua nửa đêm giờ VN
    assert dtm("2026-11-22T05:30:00Z") == "12:30 22/11/2026"
    assert parse_ts(None) is None and hm(None) == "—"


def test_to_iso_always_has_timezone():
    assert to_iso(datetime(2026, 11, 22, 12, 0)).endswith("+07:00")
    assert combine(date(2026, 11, 23), time(12, 0)) == T(23, 12)


def test_default_expected_out():
    assert default_expected_out("gio", T(22, 9), hours=3) == T(22, 12)
    assert default_expected_out("dem", T(22, 22, 30)) == T(23, 12)      # tối -> 12:00 hôm sau
    assert default_expected_out("dem", T(23, 2)) == T(23, 12)           # rạng sáng -> 12:00 cùng ngày
    assert default_expected_out("ngay", T(22, 15), days=2) == T(24, 12)
    assert default_expected_out("dai_ngay", T(22, 15), days=1) == T(24, 12)   # tối thiểu 2 ngày
    assert default_expected_out("thang", T(1, 10)) == datetime(2026, 12, 1, 12, 0, tzinfo=VN)
    with pytest.raises(ValueError):
        default_expected_out("khac", T(1))


def test_validate_checkin():
    now = T(22, 15)
    errs, warns = validate_checkin(now=now, expected_out=T(23, 12), guests=2, max_guests=2, customer_id=5)
    assert errs == [] and warns == []
    errs, _ = validate_checkin(now=now, expected_out=now, guests=1, max_guests=2, customer_id=5)
    assert any("sau giờ nhận" in e for e in errs)
    errs, _ = validate_checkin(now=now, expected_out=T(23, 12), guests=1, max_guests=2, customer_id=None)
    assert any("Chọn hoặc thêm khách" in e for e in errs)
    errs, warns = validate_checkin(now=now, expected_out=T(23, 12), guests=3, max_guests=2, customer_id=5)
    assert errs == [] and len(warns) == 1                    # vượt khách chỉ cảnh báo (bị phụ thu)
    errs, _ = validate_checkin(now=now, expected_out=T(23, 12), guests=0, max_guests=2, customer_id=5)
    assert errs


def test_validate_discount():
    assert validate_discount(0, 500000, is_owner=False) is None
    assert validate_discount(-1, 500000, is_owner=True)
    assert validate_discount(600000, 500000, is_owner=True)
    assert validate_discount(50000, 500000, is_owner=False, max_pct=5)        # 10% > 5%
    assert validate_discount(25000, 500000, is_owner=False, max_pct=5) is None
    assert validate_discount(50000, 500000, is_owner=False, max_amount=30000)
    assert validate_discount(50000, 500000, is_owner=True, max_pct=5) is None  # chủ không bị giới hạn


def test_price_lines():
    rows = price_lines({"items": [{"description": "Thuê 1 ngày", "quantity": 1, "unit_price": 350000, "amount": 350000}]})
    assert rows == [{"Khoản mục": "Thuê 1 ngày", "SL": 1, "Đơn giá": 350000, "Thành tiền": 350000}]
    assert price_lines({}) == []

"""Định dạng tiền VND và thời gian (múi giờ Asia/Ho_Chi_Minh, ngày DD/MM/YYYY)."""
from __future__ import annotations

from datetime import datetime, timezone
from zoneinfo import ZoneInfo

VN = ZoneInfo("Asia/Ho_Chi_Minh")


def vnd(n) -> str:
    """1234567 -> '1.234.567 đ' (âm: '−1.000 đ')."""
    n = int(n or 0)
    s = f"{abs(n):,}".replace(",", ".")
    return f"{'−' if n < 0 else ''}{s} đ"


def parse_ts(v) -> datetime | None:
    """Chuỗi ISO từ PostgREST (UTC hoặc có offset) -> datetime giờ Việt Nam."""
    if not v:
        return None
    if isinstance(v, datetime):
        d = v
    else:
        d = datetime.fromisoformat(str(v).replace("Z", "+00:00"))
    if d.tzinfo is None:
        d = d.replace(tzinfo=timezone.utc)
    return d.astimezone(VN)


def dt(v) -> str:
    d = parse_ts(v)
    return d.strftime("%d/%m/%Y") if d else "—"


def hm(v) -> str:
    d = parse_ts(v)
    return d.strftime("%H:%M") if d else "—"


def dtm(v) -> str:
    d = parse_ts(v)
    return d.strftime("%H:%M %d/%m/%Y") if d else "—"


def now_vn() -> datetime:
    return datetime.now(VN)


def to_iso(d: datetime) -> str:
    """Gửi lên server: luôn kèm múi giờ."""
    if d.tzinfo is None:
        d = d.replace(tzinfo=VN)
    return d.isoformat()


def combine(day, t) -> datetime:
    """date + time (naive từ widget) -> datetime giờ Việt Nam."""
    return datetime(day.year, day.month, day.day, t.hour, t.minute, tzinfo=VN)

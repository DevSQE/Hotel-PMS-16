"""Tính giá phòng (bản Python của fn_calc_price) — dùng cho chế độ demo không cần database.

Quy tắc:
- Theo giờ: làm tròn theo bước, ân hạn, giờ đầu + giờ tiếp theo.
- Qua đêm: giờ bắt đầu/kết thúc cố định trong bảng giá.
- Theo ngày: giờ bắt đầu = giờ nhận thực tế, giờ kết thúc do nhân viên nhập (exp_out);
  trả quá giờ kết thúc + thời gian cho trễ thì phụ thu theo giờ.
- Dài ngày: giờ cố định, giảm theo bậc. Theo tháng: một khoản cố định.
"""
from __future__ import annotations

import math
from datetime import datetime, timedelta

from .fmt import VN

DEFAULT_RATES = {
    "don": {
        "gio": {"gia_gio_dau": 100000, "gia_gio_tiep": 30000, "so_gio_toi_thieu": 1, "buoc_tinh_phut": 30,
                "an_han_phut": 15, "phu_thu_qua_gio": 0},
        "dem": {"gia": 220000, "gio_bat_dau": "22:00", "gio_ket_thuc": "12:00", "cho_tre_phut": 30,
                "phu_thu_tre_moi_gio": 30000, "quy_tac_vuot": "phu_thu_gio"},
        "ngay": {"gia": 280000, "cho_tre_phut": 30, "phi_tra_tre_moi_gio": 40000, "chinh_sach_tra_som": "khong_hoan"},
        "dai_ngay": {"gia_moi_ngay": 260000, "so_ngay_toi_thieu": 2, "gio_nhan": "14:00", "gio_tra": "12:00",
                     "cho_tre_phut": 30, "phi_tra_tre_moi_gio": 40000,
                     "bac_giam_gia": [{"tu_ngay": 3, "giam_phan_tram": 5}, {"tu_ngay": 7, "giam_phan_tram": 10}]},
        "thang": {"gia": 2800000},
    },
    "doi": {
        "gio": {"gia_gio_dau": 120000, "gia_gio_tiep": 40000, "so_gio_toi_thieu": 1, "buoc_tinh_phut": 30,
                "an_han_phut": 15, "phu_thu_qua_gio": 0},
        "dem": {"gia": 280000, "gio_bat_dau": "22:00", "gio_ket_thuc": "12:00", "cho_tre_phut": 30,
                "phu_thu_tre_moi_gio": 40000, "quy_tac_vuot": "phu_thu_gio"},
        "ngay": {"gia": 350000, "cho_tre_phut": 30, "phi_tra_tre_moi_gio": 50000, "chinh_sach_tra_som": "khong_hoan"},
        "dai_ngay": {"gia_moi_ngay": 320000, "so_ngay_toi_thieu": 2, "gio_nhan": "14:00", "gio_tra": "12:00",
                     "cho_tre_phut": 30, "phi_tra_tre_moi_gio": 50000,
                     "bac_giam_gia": [{"tu_ngay": 3, "giam_phan_tram": 5}, {"tu_ngay": 7, "giam_phan_tram": 10}]},
        "thang": {"gia": 3500000},
    },
}
MONEY_KEYS = {"gia", "gia_gio_dau", "gia_gio_tiep", "gia_moi_ngay", "phu_thu_qua_gio", "phu_thu_tre_moi_gio",
              "phi_tra_tre_moi_gio"}


def blank_rates() -> dict:
    """Bảng giá trống cho website mới: giữ quy tắc (giờ, ân hạn…), mọi số tiền = 0 để chủ nhập."""
    from copy import deepcopy
    out = deepcopy(DEFAULT_RATES)
    for plans in out.values():
        for cfg in plans.values():
            for k in cfg:
                if k in MONEY_KEYS:
                    cfg[k] = 0
    return out


EXTRA_GUEST_FEE = 80000   # phụ thu mỗi khách vượt, mỗi đêm/ngày


def _hm(s: str) -> tuple[int, int]:
    h, m = s.split(":")
    return int(h), int(m)


def _at(d: datetime, s: str) -> datetime:
    h, m = _hm(s)
    return d.replace(hour=h, minute=m, second=0, microsecond=0)


def _day0(d: datetime) -> datetime:
    return d.replace(hour=0, minute=0, second=0, microsecond=0)


def _fail(msg: str) -> dict:
    return {"ok": False, "message": msg}


def calc_price(cfg: dict | None, rental: str, t_in: datetime, t_out: datetime, *, max_guests: int = 2,
               guests: int = 1, exp_out: datetime | None = None, extra_guest_fee: int = EXTRA_GUEST_FEE) -> dict:
    t_in, t_out = t_in.astimezone(VN), t_out.astimezone(VN)
    exp_out = exp_out.astimezone(VN) if exp_out else None
    if not t_out > t_in:
        return _fail("Giờ trả phải sau giờ nhận")
    if not cfg:
        return _fail("Chưa cấu hình giá")
    items: list[dict] = []
    units = 1

    def push(kind, desc, qty, unit, price, amount):
        items.append({"kind": kind, "description": desc, "quantity": qty, "unit": unit,
                      "unit_price": int(price), "amount": int(amount)})

    hm = lambda d: d.strftime("%H:%M")
    if rental == "gio":
        if not cfg.get("gia_gio_dau"):
            return _fail("Chưa cấu hình giá giờ đầu")
        mins = (t_out - t_in).total_seconds() / 60
        step = cfg["buoc_tinh_phut"] if cfg.get("buoc_tinh_phut") in (15, 30, 60) else 60
        billable = max(mins - cfg["an_han_phut"], 0)
        hours = max(math.ceil(billable / step) * step / 60, cfg["so_gio_toi_thieu"])
        push("tien_phong", "Giờ đầu", 1, "giờ", cfg["gia_gio_dau"], cfg["gia_gio_dau"])
        if hours > 1:
            ex = hours - 1
            push("tien_phong", f"Giờ tiếp theo ({ex:g} giờ)", ex, "giờ", cfg["gia_gio_tiep"],
                 round(ex * cfg["gia_gio_tiep"]))
        if exp_out and cfg.get("phu_thu_qua_gio", 0) > 0 and t_out > exp_out + timedelta(minutes=cfg["an_han_phut"]):
            push("qua_gio", "Phụ thu quá giờ dự kiến", 1, "lần", cfg["phu_thu_qua_gio"], cfg["phu_thu_qua_gio"])
        label = f"{round(mins)} phút · tính {hours:g} giờ"
    elif rental == "dem":
        if not cfg.get("gia"):
            return _fail("Chưa cấu hình giá qua đêm")
        sh, sm = _hm(cfg["gio_bat_dau"])
        night = _day0(t_in)
        if t_in.hour * 60 + t_in.minute < sh * 60 + sm:
            night -= timedelta(days=1)
        units = max(1, round((_day0(t_out) - night).total_seconds() / 86400))
        std = _at(night + timedelta(days=units), cfg["gio_ket_thuc"])
        over = (t_out - std).total_seconds() / 60
        if over > cfg["cho_tre_phut"] and cfg.get("quy_tac_vuot") == "chuyen_sang_ngay":
            units += math.ceil((over - cfg["cho_tre_phut"]) / 1440)
            over = 0
        push("tien_phong", f"Qua đêm ({units} đêm, {cfg['gio_bat_dau']}–{cfg['gio_ket_thuc']})", units, "đêm",
             cfg["gia"], cfg["gia"] * units)
        if over > cfg["cho_tre_phut"] and cfg.get("phu_thu_tre_moi_gio", 0) > 0:
            h = math.ceil((over - cfg["cho_tre_phut"]) / 60)
            push("qua_gio", f"Trả phòng trễ {h} giờ", h, "giờ", cfg["phu_thu_tre_moi_gio"],
                 h * cfg["phu_thu_tre_moi_gio"])
        label = f"{units} đêm" + (f" · trễ {round(over)} phút" if over > cfg["cho_tre_phut"] else "")
    elif rental in ("ngay", "dai_ngay"):
        base = cfg.get("gia") if rental == "ngay" else cfg.get("gia_moi_ngay")
        if not base:
            return _fail("Chưa cấu hình giá theo " + ("ngày" if rental == "ngay" else "dài ngày"))
        pct = 0
        if rental == "ngay":
            end = exp_out or t_out
            # Trả sớm: "không hoàn" tính đủ số ngày đã đặt; "hoàn theo ngày" tính ngày thực ở.
            bill_end = end if (cfg.get("chinh_sach_tra_som") == "khong_hoan" and exp_out) else min(t_out, end)
            units = max(1, round((_day0(bill_end) - _day0(t_in)).total_seconds() / 86400))
            over = (t_out - end).total_seconds() / 60 if exp_out else 0
            rng = f"{hm(t_in)}–{hm(end)}"
        else:
            units = max(1, round((_day0(t_out) - _day0(t_in)).total_seconds() / 86400))
            std = _at(_day0(t_in) + timedelta(days=units), cfg["gio_tra"])
            over = (t_out - std).total_seconds() / 60
            units = max(units, cfg["so_ngay_toi_thieu"])
            for tier in cfg.get("bac_giam_gia", []):
                if units >= tier["tu_ngay"]:
                    pct = max(pct, tier["giam_phan_tram"])
            pct = min(max(pct, 0), 100)
            rng = f"{cfg['gio_nhan']}–{cfg['gio_tra']}"
        if over <= cfg["cho_tre_phut"]:
            over = 0
        price = round(base * (100 - pct) / 100)
        push("tien_phong", f"Thuê {units} ngày (đã giảm {pct}%, {rng})" if pct else f"Thuê {units} ngày ({rng})",
             units, "ngày", price, price * units)
        if over > 0 and cfg.get("phi_tra_tre_moi_gio", 0) > 0:
            h = math.ceil(over / 60)
            push("qua_gio", f"Trả phòng trễ {h} giờ", h, "giờ", cfg["phi_tra_tre_moi_gio"], h * cfg["phi_tra_tre_moi_gio"])
        label = f"{units} ngày" + (f" · giảm {pct}%" if pct else "")
    elif rental == "thang":
        if not cfg.get("gia"):
            return _fail("Chưa cấu hình giá thuê tháng")
        push("tien_phong", "Tiền thuê tháng", 1, "tháng", cfg["gia"], cfg["gia"])
        label = "1 tháng"
    else:
        return _fail(f"Loại thuê không hợp lệ: {rental}")

    extra = max(guests - max_guests, 0)
    if extra > 0 and extra_guest_fee > 0:
        mult = units if rental in ("dem", "ngay", "dai_ngay") else 1
        push("khach_them", f"Phụ thu {extra} khách vượt (tối đa {max_guests}/phòng)", extra * mult, "khách",
             extra_guest_fee, extra * extra_guest_fee * mult)
    return {"ok": True, "items": items, "subtotal": sum(i["amount"] for i in items), "duration": {"label": label},
            "rate_snapshot": {"config": cfg}}

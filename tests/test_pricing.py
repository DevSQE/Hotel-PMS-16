from datetime import datetime

from app.fmt import VN
from app.pricing import DEFAULT_RATES, calc_price

R = DEFAULT_RATES["doi"]


def E(d, h=0, m=0):
    return datetime(2026, 11, d, h, m, tzinfo=VN)


def sub(rt, t_in, t_out, exp=None, guests=2, room="doi", cfg=None):
    r = calc_price(cfg or DEFAULT_RATES[room][rt], rt, t_in, t_out, max_guests=2 if room == "doi" else 1,
                   guests=guests, exp_out=exp)
    assert r["ok"], r
    return r["subtotal"]


def test_gio():
    assert sub("gio", E(22, 9), E(22, 10)) == 120000
    assert sub("gio", E(22, 9), E(22, 11)) == 120000 + 40000          # 2 giờ
    assert sub("gio", E(22, 9), E(22, 10, 10)) == 120000              # ân hạn 15'
    assert sub("gio", E(22, 9), E(22, 10, 20)) == 120000 + 20000      # +30' = 0,5 giờ


def test_dem_fixed_hours():
    assert sub("dem", E(22, 22, 30), E(23, 11)) == 280000
    assert sub("dem", E(22, 22, 30), E(23, 12, 20)) == 280000          # trong 30' cho trễ
    assert sub("dem", E(22, 22, 30), E(23, 14)) == 280000 + 2 * 40000
    assert sub("dem", E(22, 22, 30), E(25, 11)) == 3 * 280000
    assert sub("dem", E(23, 2), E(23, 11)) == 280000                   # rạng sáng thuộc đêm trước


def test_ngay_end_time_entered_by_staff():
    assert sub("ngay", E(22, 15, 30), E(23, 11), E(23, 12)) == 350000
    assert sub("ngay", E(22, 15, 30), E(23, 12, 20), E(23, 12)) == 350000              # trong 30' cho trễ
    assert sub("ngay", E(22, 15, 30), E(23, 14, 10), E(23, 12)) == 350000 + 3 * 50000  # trễ 130' -> 3 giờ
    assert sub("ngay", E(22, 9), E(23, 16), E(23, 15)) == 350000 + 50000               # bắt đầu = giờ nhận thực
    assert sub("ngay", E(22, 15), E(23, 10), E(25, 12)) == 3 * 350000                  # không hoàn tiền
    cfg = dict(R["ngay"], chinh_sach_tra_som="hoan_theo_ngay")
    assert sub("ngay", E(22, 15), E(23, 10), E(25, 12), cfg=cfg) == 350000
    assert sub("ngay", E(22, 15), E(23, 18)) == 350000                                 # không có giờ kết thúc
    r = calc_price(R["ngay"], "ngay", E(22, 15), E(23, 11), exp_out=E(23, 12))
    assert "15:00–12:00" in r["items"][0]["description"]


def test_dai_ngay_and_thang():
    assert sub("dai_ngay", E(22, 14), E(25, 12)) == 3 * round(320000 * 0.95)
    assert sub("dai_ngay", E(22, 14), E(29, 12)) == 7 * round(320000 * 0.90)
    assert calc_price(R["dai_ngay"], "dai_ngay", E(22, 14), E(23, 12))["items"][0]["quantity"] == 2
    assert sub("thang", E(1, 10), E(30, 10)) == 3500000


def test_extra_guest_and_errors():
    assert sub("ngay", E(22, 15), E(23, 11), E(23, 12), guests=3) == 350000 + 80000
    assert not calc_price(R["gio"], "gio", E(22, 10), E(22, 9))["ok"]
    assert not calc_price(None, "gio", E(22, 9), E(22, 10))["ok"]
    assert not calc_price({"gia": 0}, "dem", E(22, 22), E(23, 11))["ok"]

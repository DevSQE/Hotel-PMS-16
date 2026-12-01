"""Dữ liệu mẫu CHỈ dùng cho test (app không có dữ liệu giả)."""
from copy import deepcopy
from datetime import timedelta

from app.demo_store import DemoDB, seed
from app.fmt import now_vn
from app.pricing import DEFAULT_RATES

CUSTOMERS = [("Nguyễn Văn Hùng", "0905123456"), ("Trần Thị Mai", "0987654321"), ("Lê Quốc Bảo", "0912000111"),
             ("Phạm Thị Lan", "0933222444"), ("Võ Minh Tuấn", "0977888999")]


def sample_state() -> dict:
    db, now = seed(), now_vn()
    db["rates"] = deepcopy(DEFAULT_RATES)
    for n, price, cost in (("Nước suối", 10000, 5000), ("Coca", 15000, 9000), ("Bia", 30000, 20000)):
        db["seq"]["prod"] += 1
        db["products"].append({"product_id": db["seq"]["prod"], "name": n, "category": "khac", "unit": "chai",
                               "selling_price": price, "purchase_price": cost, "ton_kho": 24, "min_stock": 5,
                               "is_active": True})
    for n, p in CUSTOMERS:
        db["seq"]["cust"] += 1
        db["customers"].append({"id": db["seq"]["cust"], "full_name": n, "phone": p, "is_blacklist": False})
    room = lambda c: next(r for r in db["rooms"] if r["code"] == c)
    # Khách đang ở
    for code, cust, rt, in_off, out_off in [("P102", 1, "dem", timedelta(hours=-14), timedelta(hours=1)),
                                            ("P201", 2, "ngay", timedelta(hours=-20), timedelta(hours=4)),
                                            ("P301", 3, "gio", timedelta(hours=-1, minutes=-10), timedelta(minutes=50))]:
        r = room(code)
        db["seq"]["stay"] += 1
        cfg = db["rates"][r["room_type"]][rt]
        db["stays"].append({"id": db["seq"]["stay"], "room_id": r["id"], "customer_id": cust, "rental_type": rt,
                            "actual_in": now + in_off, "expected_out": now + out_off, "actual_out": None,
                            "guest_count": 1, "rate_snapshot": {"config": deepcopy(cfg)}})
        r["status"] = "dang_thue"
    db["rooms"][2].update(status="dang_ve_sinh", needs_cleaning=True)      # P103
    db["rooms"][11].update(status="bao_tri")                                # P304
    db["deposits"].append({"id": 1, "customer_id": 2, "amount": 200000, "status": "dang_giu"})
    # Một hoá đơn cũ còn nợ để màn tổng quan có công nợ
    db["seq"]["inv"] += 1
    db["invoices"].append({"id": 1, "code": "HD-0001", "kind": "phong", "stay_id": None, "customer_id": 4,
                           "subtotal": 560000, "discount": 0, "deposit_applied": 0, "total": 560000,
                           "status": "da_chot", "issued_at": now - timedelta(days=1)})
    db["payments"].append({"id": 1, "invoice_id": 1, "amount": 300000, "method": "tien_mat", "bank_confirmed": True,
                           "paid_at": now - timedelta(days=1)})
    db["seq"]["pay"] = 1
    return db


def sample_db(role: str = "owner") -> DemoDB:
    return DemoDB(sample_state(), role)

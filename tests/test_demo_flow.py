import inspect
import re
from datetime import timedelta
from pathlib import Path

import pytest

from app.demo_store import DemoDB, DemoError, seed
from tests.fixtures import sample_db
from app.fmt import now_vn, to_iso

ROOT = Path(__file__).resolve().parents[1]


def store(role="owner"):
    return sample_db(role)


def blank(role="owner"):
    return DemoDB(seed(), role)


def room_id(d, code):
    return next(r["id"] for r in d.s["rooms"] if r["code"] == code)


def test_fresh_site_has_no_fake_data():
    d = blank()
    s = d.s
    assert len(s["rooms"]) == 16 and all(r["status"] == "trong" and not r["needs_cleaning"] for r in s["rooms"])
    for k in ("customers", "identity", "stays", "invoices", "payments", "orders", "deposits", "products"):
        assert s[k] == [], k
    assert d.fn_dashboard()["phong"]["trong"] == 16
    assert d.fn_dashboard()["cong_no_tong"] == 0
    # bảng giá trống: mọi số tiền = 0, chưa cho nhận phòng cho tới khi chủ nhập giá
    assert s["rates"]["doi"]["ngay"]["gia"] == 0 and s["rates"]["doi"]["dem"]["gia"] == 0
    exp = now_vn() + timedelta(days=1)
    with pytest.raises(DemoError, match="Chưa cấu hình giá"):
        d.rpc("fn_checkin", {"p_room_id": room_id(d, "P101"), "p_customer_id": 1, "p_rental_type": "ngay",
                             "p_expected_out": to_iso(exp)})


def test_owner_setup_and_staff_blocked():
    d = blank()
    cfg = dict(d.s["rates"]["don"]["gio"], gia_gio_dau=90000)
    d.rpc("fn_update_rate_plan", {"p_room_type": "don", "p_rental_type": "gio", "p_config": cfg})
    assert d.select("rate_plans", eq={"room_type": "don", "rental_type": "gio", "effective_to": None})[0]["config"]["gia_gio_dau"] == 90000
    rid = d.rpc("fn_add_room", {"p_code": "P501", "p_floor": 5, "p_room_type": "doi"})
    d.rpc("fn_rename_room", {"p_room_id": rid, "p_new_code": "P502"})
    assert d._room(rid)["code"] == "P502" and d._room(rid)["max_guests"] == 2
    with pytest.raises(DemoError):
        d.rpc("fn_add_room", {"p_code": "p101", "p_floor": 1, "p_room_type": "doi"})       # trùng mã (không phân biệt hoa thường)
    with pytest.raises(DemoError):
        d.rpc("fn_rename_room", {"p_room_id": rid, "p_new_code": "P101"})
    s = blank("staff")
    for call in (lambda: s.rpc("fn_add_room", {"p_code": "X", "p_floor": 1, "p_room_type": "don"}),
                 lambda: s.rpc("fn_update_rate_plan", {"p_room_type": "don", "p_rental_type": "gio", "p_config": {}}),
                 lambda: s.insert("products", {"name": "x"})):
        with pytest.raises(DemoError):
            call()


def test_page_rpc_calls_match_store_and_sql_signatures():
    """Mọi lời gọi db.rpc(...) trong giao diện phải khớp tên hàm và tên tham số (demo + SQL)."""
    sql = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "supabase" / "migrations").glob("*.sql"))
    for f in (ROOT / "app").glob("pages_*.py"):
        text = f.read_text(encoding="utf-8")
        for m in re.finditer(r'db\.rpc\(\s*"(\w+)"(?:,\s*\{(.*?)\})?\s*\)', text, re.S):
            name, body = m.group(1), m.group(2) or ""
            keys = set(re.findall(r'"(p_\w+)"\s*:', body))
            fn = getattr(DemoDB, name, None)
            assert fn, f"{f.name}: demo thiếu {name}"
            assert keys <= set(inspect.signature(fn).parameters), f"{f.name}:{name} tham số demo sai {keys}"
            sig = re.search(rf"FUNCTION {name}\((.*?)\)\s*(?:RETURNS|\n)", sql, re.S)
            assert sig, f"SQL thiếu {name}"
            sql_params = set(re.findall(r"\b(p_\w+)\b", sig.group(1)))
            assert keys <= sql_params, f"{f.name}:{name} tham số SQL sai {keys - sql_params}"


def test_checkin_checkout_with_deposit_discount_and_payment():
    d = store()
    rid = room_id(d, "P101")
    exp = now_vn() + timedelta(days=1)
    res = d.rpc("fn_checkin", {"p_room_id": rid, "p_customer_id": 2, "p_rental_type": "ngay",
                               "p_expected_out": to_iso(exp), "p_guest_count": 2})
    assert res["ok"] and res["price"]["subtotal"] == 350000
    with pytest.raises(DemoError):                         # phòng đang có khách
        d.rpc("fn_checkin", {"p_room_id": rid, "p_customer_id": 3, "p_rental_type": "ngay", "p_expected_out": to_iso(exp)})
    out = d.rpc("fn_checkout", {"p_stay_id": res["stay_id"], "p_discount": 50000, "p_apply_deposit": True})
    assert out["subtotal"] == 350000 and out["discount"] == 50000
    assert out["deposit_applied"] == 200000 and out["total"] == 100000       # 350k − 50k − cọc 200k
    room = d._room(rid)
    assert room["status"] == "dang_ve_sinh" and room["needs_cleaning"]
    with pytest.raises(DemoError):                          # chưa dọn xong thì chưa cho nhận
        d.rpc("fn_checkin", {"p_room_id": rid, "p_customer_id": 3, "p_rental_type": "ngay", "p_expected_out": to_iso(exp)})
    with pytest.raises(DemoError):
        d.rpc("fn_record_payment", {"p_invoice_id": out["invoice_id"], "p_amount": 100001, "p_method": "tien_mat"})
    assert d.rpc("fn_record_payment", {"p_invoice_id": out["invoice_id"], "p_amount": 100000,
                                       "p_method": "tien_mat"})["con_lai"] == 0
    d.rpc("fn_set_room_status", {"p_room_id": rid, "p_status": "trong"})
    assert not d._room(rid)["needs_cleaning"]


def test_transfer_counts_only_when_confirmed():
    d = store()
    inv = d.s["invoices"][0]                                # còn nợ 260k
    d.rpc("fn_record_payment", {"p_invoice_id": inv["id"], "p_amount": 100000, "p_method": "chuyen_khoan",
                                "p_bank_confirmed": False})
    assert d._paid(inv["id"]) == 300000
    d.rpc("fn_record_payment", {"p_invoice_id": inv["id"], "p_amount": 100000, "p_method": "chuyen_khoan",
                                "p_bank_confirmed": True})
    assert d._paid(inv["id"]) == 400000


def test_minibar_stock_and_room_bill():
    d = store()
    stay = next(s for s in d.s["stays"] if d._room(s["room_id"])["code"] == "P102")
    o = d.rpc("fn_create_service_order", {"p_room_id": stay["room_id"], "p_stay_id": stay["id"],
                                          "p_items": [{"product_id": 1, "quantity": 2}, {"product_id": 3, "quantity": 1}]})
    assert o["total"] == 2 * 10000 + 30000
    d.rpc("fn_confirm_service_order", {"p_order_id": o["service_order_id"]})
    prod = {p["product_id"]: p for p in d.s["products"]}
    assert prod[1]["ton_kho"] == 22 and prod[3]["ton_kho"] == 23
    board = next(r for r in d.room_board() if r["code"] == "P102")
    assert board["drinks_pending"] == 50000
    out = d.rpc("fn_checkout", {"p_stay_id": stay["id"]})
    inv = next(i for i in d.s["invoices"] if i["id"] == out["invoice_id"])
    assert any(i["kind"] == "do_uong" for i in inv["items"])
    with pytest.raises(DemoError):                                  # hết hàng
        o2 = d.rpc("fn_create_service_order", {"p_room_id": 1, "p_stay_id": 1,
                                               "p_items": [{"product_id": 3, "quantity": 99}]})
        d.rpc("fn_confirm_service_order", {"p_order_id": o2["service_order_id"]})


def test_staff_limits_and_dashboard_roles():
    d = store("staff")
    assert "hom_nay" not in d.fn_dashboard()                        # nhân viên không thấy tài chính
    with pytest.raises(DemoError):
        d.fn_set_room_status(room_id(d, "P104"), "bao_tri")
    stay = next(s for s in d.s["stays"] if d._room(s["room_id"])["code"] == "P201")
    with pytest.raises(DemoError):
        d.fn_checkout(stay["id"], p_discount=999999)
    assert "hom_nay" in store("owner").fn_dashboard()
    assert store("owner").fn_dashboard()["cong_no_tong"] == 260000

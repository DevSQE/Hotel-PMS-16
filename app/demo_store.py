"""Kho dữ liệu demo trong bộ nhớ, bắt chước các hàm/view của Supabase mà giao diện đang gọi.

Dùng khi chưa cấu hình Supabase. Bắt đầu SẠCH: chỉ có 16 phòng, bảng giá và danh mục đồ uống;
không có khách, lượt ở, hoá đơn hay thanh toán giả. Dữ liệu nằm trong phiên trình duyệt.
"""
from __future__ import annotations

from copy import deepcopy
from datetime import timedelta

from .fmt import now_vn, parse_ts
from .pricing import blank_rates, calc_price

ROOMS = [("P101", 1, "doi", 2), ("P102", 1, "doi", 2), ("P103", 1, "doi", 2), ("P104", 1, "doi", 2),
         ("P201", 2, "doi", 2), ("P202", 2, "doi", 2), ("P203", 2, "doi", 2), ("P204", 2, "doi", 2),
         ("P301", 3, "don", 1), ("P302", 3, "don", 1), ("P303", 3, "don", 1), ("P304", 3, "don", 1),
         ("P401", 4, "don", 1), ("P402", 4, "don", 1), ("P403", 4, "don", 1), ("P404", 4, "don", 1)]
class DemoError(Exception):
    pass


def _iso(d):
    return d


def seed() -> dict:
    """Website mới nguyên: có 16 phòng (đều trống) và bảng giá trống. Không có khách, giao dịch, đồ uống."""
    db = {"seq": {"stay": 0, "inv": 0, "order": 0, "pay": 0, "cust": 0, "dep": 0, "room": 0, "prod": 0},
          "rooms": [], "customers": [], "identity": [], "stays": [], "invoices": [], "payments": [],
          "orders": [], "deposits": [], "products": [], "rates": blank_rates(), "audit": [], "help_articles": {}, "help_progress": []}
    for i, (code, fl, tp, mg) in enumerate(ROOMS, 1):
        db["rooms"].append({"id": i, "code": code, "floor": fl, "room_type": tp, "max_guests": mg, "status": "trong",
                            "needs_cleaning": False, "sort_order": i, "is_active": True})
    db["seq"]["room"] = len(ROOMS)
    return db


class DemoDB:
    def __init__(self, state: dict, role: str = "owner"):
        self.s, self.role = state, role

    # ------------------------------------------------------------ helpers
    def _room(self, rid):
        r = next((x for x in self.s["rooms"] if x["id"] == rid), None)
        if not r:
            raise DemoError("Phong khong ton tai.")
        return r

    def _open_stay(self, rid):
        return next((x for x in self.s["stays"] if x["room_id"] == rid and not x["actual_out"]), None)

    def _paid(self, inv_id):
        return sum(p["amount"] for p in self.s["payments"]
                   if p["invoice_id"] == inv_id and (p["method"] == "tien_mat" or p["bank_confirmed"]))

    def _drinks_pending(self, stay_id):
        return sum(o["total"] for o in self.s["orders"] if o["stay_id"] == stay_id and o["status"] == "da_xac_nhan"
                   and o["settlement"] == "ghi_vao_hoa_don" and not o["invoice_id"])

    def _price(self, room, rental, t_in, t_out, guests, exp, snapshot=None):
        cfg = (snapshot or {}).get("config") or self.s["rates"][room["room_type"]].get(rental)
        return calc_price(cfg, rental, parse_ts(t_in), parse_ts(t_out), max_guests=room["max_guests"],
                          guests=int(guests or 1), exp_out=parse_ts(exp) if exp else None)

    # ------------------------------------------------------------ views
    def room_board(self):
        rows = []
        for r in sorted(self.s["rooms"], key=lambda x: x["sort_order"]):
            st = self._open_stay(r["id"])
            cu = next((c for c in self.s["customers"] if st and c["id"] == st["customer_id"]), None)
            rows.append({"room_id": r["id"], "code": r["code"], "floor": r["floor"], "room_type": r["room_type"],
                         "max_guests": r["max_guests"], "status": r["status"], "needs_cleaning": r["needs_cleaning"],
                         "stay_id": st["id"] if st else None, "guest_name": cu["full_name"] if cu else None,
                         "guest_phone": cu["phone"] if cu else None,
                         "rental_type": st["rental_type"] if st else None,
                         "actual_in": st["actual_in"] if st else None, "expected_out": st["expected_out"] if st else None,
                         "guest_count": st["guest_count"] if st else None,
                         "decl_pending": 1 if st else 0,
                         "drinks_pending": self._drinks_pending(st["id"]) if st else 0,
                         "next_booking_in": None, "next_guest": None})
        return rows

    def inventory(self):
        return [dict(p, sap_het=p["ton_kho"] <= p["min_stock"]) for p in self.s["products"]]

    # ------------------------------------------------------------ rpc
    def rpc(self, name, p):
        fn = getattr(self, "fn_" + name.removeprefix("fn_"), None)
        if not fn:
            raise DemoError(f"Chức năng {name} chưa có trong bản demo.")
        return fn(**p)

    def fn_dashboard(self, p_date=None):
        rooms = [r for r in self.s["rooms"] if r["is_active"]]
        cnt = lambda st: sum(1 for r in rooms if r["status"] == st)
        today = now_vn().date()
        inv_today = [i for i in self.s["invoices"] if i["status"] == "da_chot" and parse_ts(i["issued_at"]).date() == today]
        out = {"ngay": str(today), "la_chu": self.role == "owner",
               "phong": {"tong": len(rooms), "trong": cnt("trong"), "dang_thue": cnt("dang_thue"), "da_dat": cnt("da_dat"),
                         "dang_ve_sinh": cnt("dang_ve_sinh"), "bao_tri": cnt("bao_tri")},
               "van_hanh": {"nhan_phong_hom_nay": sum(1 for s in self.s["stays"] if parse_ts(s["actual_in"]).date() == today),
                            "tra_phong_hom_nay": sum(1 for s in self.s["stays"] if s["actual_out"] and parse_ts(s["actual_out"]).date() == today),
                            "dat_phong_7_ngay": 0},
               "luu_tru": {"chua_khai": sum(1 for s in self.s["stays"] if not s["actual_out"]), "qua_han": 0},
               "ton_kho_thap": [{"san_pham": p["name"], "ton_kho": p["ton_kho"], "ton_toi_thieu": p["min_stock"]}
                                for p in self.s["products"] if p["ton_kho"] <= p["min_stock"]]}
        if self.role == "owner":
            pays = [x for x in self.s["payments"] if parse_ts(x["paid_at"]).date() == today
                    and (x["method"] == "tien_mat" or x["bank_confirmed"])]
            out["hom_nay"] = {"doanh_thu_ghi_nhan": sum(i["subtotal"] - i["discount"] for i in inv_today),
                              "thuc_thu": sum(x["amount"] for x in pays), "chi_phi": 0,
                              "dong_tien_rong": sum(x["amount"] for x in pays)}
            out["cong_no_tong"] = sum(max(i["total"] - self._paid(i["id"]), 0) for i in self.s["invoices"] if i["status"] == "da_chot")
            out["coc_dang_giu"] = sum(d["amount"] for d in self.s["deposits"] if d["status"] == "dang_giu")
        return out

    def fn_calc_price(self, p_room_id, p_rental_type, p_time_in, p_time_out, p_guest_count=1, p_expected_out=None,
                      p_rate_snapshot=None):
        return self._price(self._room(p_room_id), p_rental_type, p_time_in, p_time_out, p_guest_count,
                           p_expected_out, p_rate_snapshot)

    def fn_set_room_status(self, p_room_id, p_status, p_note=None):
        r = self._room(p_room_id)
        if self._open_stay(r["id"]):
            raise DemoError(f"Phong {r['code']} dang co khach.")
        if p_status == "bao_tri" and self.role != "owner":
            raise DemoError("Chi chu moi dat phong vao bao tri.")
        r["status"] = p_status
        r["needs_cleaning"] = p_status == "dang_ve_sinh"
        return {"ok": True}

    def fn_checkin(self, p_room_id, p_customer_id, p_rental_type, p_expected_out, p_guest_count=1, p_booking_id=None,
                   p_occupants=None, p_vehicle_plate=None, p_note=None, p_actual_in=None):
        r, now = self._room(p_room_id), now_vn()
        if r["status"] == "bao_tri":
            raise DemoError(f"Phong {r['code']} dang bao tri.")
        if r["needs_cleaning"]:
            raise DemoError(f"Phong {r['code']} chua ve sinh xong.")
        if self._open_stay(r["id"]):
            raise DemoError(f"Phong {r['code']} dang co khach o.")
        exp = parse_ts(p_expected_out)
        if exp <= now:
            raise DemoError("Gio tra phong du kien phai sau gio nhan phong.")
        price = self._price(r, p_rental_type, now, exp, p_guest_count, exp)
        if not price["ok"]:
            raise DemoError(price["message"])
        self.s["seq"]["stay"] += 1
        sid = self.s["seq"]["stay"]
        self.s["stays"].append({"id": sid, "room_id": r["id"], "customer_id": p_customer_id, "rental_type": p_rental_type,
                                "actual_in": now, "expected_out": exp, "actual_out": None, "guest_count": p_guest_count,
                                "vehicle_plate": p_vehicle_plate, "rate_snapshot": price["rate_snapshot"]})
        r["status"] = "dang_thue"
        return {"ok": True, "stay_id": sid, "so_phieu_khai_bao": 1, "price": price}

    def fn_checkout(self, p_stay_id, p_actual_out=None, p_discount=0, p_discount_reason=None, p_extra_items=None,
                    p_apply_deposit=True):
        st = next((x for x in self.s["stays"] if x["id"] == p_stay_id), None)
        if not st or st["actual_out"]:
            raise DemoError("Luot o khong ton tai hoac da tra phong.")
        r, now = self._room(st["room_id"]), now_vn()
        price = self._price(r, st["rental_type"], st["actual_in"], now, st["guest_count"], st["expected_out"],
                            st["rate_snapshot"])
        if not price["ok"]:
            raise DemoError(price["message"])
        items = list(price["items"])
        orders = [o for o in self.s["orders"] if o["stay_id"] == st["id"] and o["status"] == "da_xac_nhan"
                  and o["settlement"] == "ghi_vao_hoa_don" and not o["invoice_id"]]
        for o in orders:
            for it in o["items"]:
                items.append({"kind": "do_uong", "description": it["name"], "quantity": it["quantity"], "unit": "cái",
                              "unit_price": it["unit_price"], "amount": it["amount"]})
        subtotal = sum(i["amount"] for i in items)
        disc = max(int(p_discount or 0), 0)
        if disc > subtotal:
            raise DemoError("Giam gia khong duoc lon hon tong tien.")
        if self.role != "owner" and disc * 100 > subtotal * 10:
            raise DemoError("Nhan vien chi duoc giam toi da 10% tong hoa don.")
        due = subtotal - disc
        applied = 0
        if p_apply_deposit:
            for d in self.s["deposits"]:
                if d["customer_id"] == st["customer_id"] and d["status"] == "dang_giu" and applied < due:
                    applied += min(d["amount"], due - applied)
                    d["status"] = "da_tru"
        self.s["seq"]["inv"] += 1
        inv = {"id": self.s["seq"]["inv"], "code": f"HD-{self.s['seq']['inv']:04d}", "kind": "phong", "stay_id": st["id"],
               "customer_id": st["customer_id"], "subtotal": subtotal, "discount": disc, "discount_reason": p_discount_reason,
               "deposit_applied": applied, "total": due - applied, "status": "da_chot", "issued_at": now, "items": items}
        self.s["invoices"].append(inv)
        for o in orders:
            o["invoice_id"] = inv["id"]
        st["actual_out"] = now
        r["status"], r["needs_cleaning"] = "dang_ve_sinh", True
        return {"ok": True, "invoice_id": inv["id"], "subtotal": subtotal, "discount": disc, "deposit_applied": applied,
                "total": inv["total"], "duration": price["duration"]}

    def fn_record_payment(self, p_invoice_id, p_amount, p_method, p_bank_confirmed=None, p_note=None):
        inv = next((i for i in self.s["invoices"] if i["id"] == p_invoice_id), None)
        if not inv:
            raise DemoError("Hoa don khong ton tai.")
        if inv["status"] != "da_chot":
            raise DemoError("Chi thu tien tren hoa don da chot.")
        if not p_amount or p_amount <= 0:
            raise DemoError("So tien thu phai lon hon 0.")
        remaining = inv["total"] - self._paid(inv["id"])
        if remaining <= 0:
            raise DemoError(f"Hoa don {inv['code']} da thu du.")
        if p_amount > remaining:
            raise DemoError(f"So tien thu ({p_amount} d) vuot so con lai ({remaining} d).")
        self.s["seq"]["pay"] += 1
        self.s["payments"].append({"id": self.s["seq"]["pay"], "invoice_id": inv["id"], "amount": int(p_amount),
                                   "method": p_method, "bank_confirmed": bool(p_bank_confirmed), "paid_at": now_vn()})
        return {"ok": True, "con_lai": remaining - (p_amount if (p_method == "tien_mat" or p_bank_confirmed) else 0)}

    def fn_create_service_order(self, p_room_id, p_items, p_stay_id=None, p_settlement="ghi_vao_hoa_don", p_note=None):
        if not p_items:
            raise DemoError("Don dich vu phai co it nhat mot san pham.")
        if p_settlement == "ghi_vao_hoa_don" and not p_stay_id:
            raise DemoError("Ghi vao hoa don phong thi phai co luot o.")
        lines, total = [], 0
        for it in p_items:
            pr = next((x for x in self.s["products"] if x["product_id"] == it["product_id"] and x["is_active"]), None)
            if not pr:
                raise DemoError(f"San pham id={it['product_id']} khong ton tai hoac da ngung ban.")
            amt = pr["selling_price"] * int(it["quantity"])
            total += amt
            lines.append({"product_id": pr["product_id"], "name": pr["name"], "quantity": int(it["quantity"]),
                          "unit_price": pr["selling_price"], "amount": amt})
        self.s["seq"]["order"] += 1
        self.s["orders"].append({"id": self.s["seq"]["order"], "room_id": p_room_id, "stay_id": p_stay_id,
                                 "settlement": p_settlement, "total": total, "status": "mo", "items": lines,
                                 "invoice_id": None})
        return {"ok": True, "service_order_id": self.s["seq"]["order"], "total": total}

    def fn_confirm_service_order(self, p_order_id):
        o = next((x for x in self.s["orders"] if x["id"] == p_order_id), None)
        if not o or o["status"] != "mo":
            raise DemoError("Don khong ton tai hoac da xu ly.")
        low = False
        for it in o["items"]:           # kiểm tra đủ hàng trước khi trừ kho
            pr = next(x for x in self.s["products"] if x["product_id"] == it["product_id"])
            if pr["ton_kho"] < it["quantity"]:
                raise DemoError(f"Khong du ton kho: {pr['name']} (con {pr['ton_kho']}).")
        for it in o["items"]:
            pr = next(x for x in self.s["products"] if x["product_id"] == it["product_id"])
            pr["ton_kho"] -= it["quantity"]
            low = low or pr["ton_kho"] <= pr["min_stock"]
        o["status"] = "da_xac_nhan"
        inv_id = None
        if o["settlement"] == "tra_ngay":
            self.s["seq"]["inv"] += 1
            inv_id = self.s["seq"]["inv"]
            st = next((x for x in self.s["stays"] if x["id"] == o["stay_id"]), None)
            self.s["invoices"].append({"id": inv_id, "code": f"HD-{inv_id:04d}", "kind": "dich_vu", "stay_id": o["stay_id"],
                                       "customer_id": st["customer_id"] if st else 0, "subtotal": o["total"], "discount": 0,
                                       "deposit_applied": 0, "total": o["total"], "status": "da_chot", "issued_at": now_vn()})
            o["invoice_id"] = inv_id
        return {"ok": True, "invoice_id": inv_id, "total": o["total"], "canh_bao_ton_kho": low}

    # ------------------------------------------------------------ hướng dẫn
    def fn_help_list(self):
        rows = list(self.s["help_articles"].values())
        if self.role != "owner":
            rows = [a for a in rows if a.get("published", True) and a.get("roles") == "all"]
        sup = [a["slug"] for a in self.s["help_articles"].values() if not a.get("published", True) or a.get("roles") != "all"]
        return {"articles": [dict(a) for a in rows], "suppressed": sup}

    def fn_help_save_article(self, p_article):
        self._owner()
        a = dict(p_article)
        slug = str(a.get("slug", "")).strip()
        if not slug or not str(a.get("title", "")).strip() or not str(a.get("purpose", "")).strip():
            raise DemoError("Can ma bai, tieu de va muc dich.")
        if a.get("roles") not in ("all", "owner"):
            raise DemoError("Vai tro hien thi khong hop le.")
        old = self.s["help_articles"].get(slug)
        a["version"] = int((old or a).get("version", 0)) + 1
        self.s["help_articles"][slug] = a
        return {"ok": True, "slug": slug, "version": a["version"]}

    def fn_help_mark_progress(self, p_slug, p_done=True):
        key = (self.s.get("uid", "demo"), p_slug)
        if p_done and key not in self.s["help_progress"]:
            self.s["help_progress"].append(key)
        return {"ok": True}

    # ------------------------------------------------------------ thiết lập (chỉ chủ)
    def _owner(self):
        if self.role != "owner":
            raise DemoError("Chi chu nha nghi duoc thiet lap.")

    def fn_update_rate_plan(self, p_room_type, p_rental_type, p_config):
        self._owner()
        self.s["rates"][p_room_type][p_rental_type] = dict(p_config)
        return 1

    def fn_stock_transaction(self, p_product_id, p_kind, p_quantity, p_unit_cost=None, p_note=None, p_create_expense=False):
        self._owner()
        pr = next((x for x in self.s["products"] if x["product_id"] == p_product_id), None)
        if not pr:
            raise DemoError("San pham khong ton tai.")
        if p_kind in ("nhap_kho", "tra_lai"):
            if p_quantity <= 0:
                raise DemoError("So luong phai lon hon 0.")
            pr["ton_kho"] += p_quantity
            if p_unit_cost:
                pr["purchase_price"] = int(p_unit_cost)
        elif p_kind == "dieu_chinh":
            pr["ton_kho"] = max(pr["ton_kho"] + p_quantity, 0)
        else:
            raise DemoError("Loai giao dich kho chua ho tro trong ban demo.")
        return {"ok": True, "quantity": pr["ton_kho"], "canh_bao_het_hang": pr["ton_kho"] <= pr["min_stock"]}

    def fn_add_room(self, p_code, p_floor, p_room_type, p_max_guests=None):
        self._owner()
        code = (p_code or "").strip()
        if not code:
            raise DemoError("Ma phong khong duoc de trong.")
        if any(r["code"].lower() == code.lower() for r in self.s["rooms"]):
            raise DemoError(f"Ma phong {code} da ton tai.")
        self.s["seq"]["room"] += 1
        rid = self.s["seq"]["room"]
        self.s["rooms"].append({"id": rid, "code": code, "floor": int(p_floor), "room_type": p_room_type,
                                "max_guests": int(p_max_guests or (2 if p_room_type == "doi" else 1)), "status": "trong",
                                "needs_cleaning": False, "sort_order": rid, "is_active": True})
        return rid

    def fn_rename_room(self, p_room_id, p_new_code):
        self._owner()
        code = (p_new_code or "").strip()
        r = self._room(p_room_id)
        if not code:
            raise DemoError("Ma phong khong duoc de trong.")
        if any(x["id"] != r["id"] and x["code"].lower() == code.lower() for x in self.s["rooms"]):
            raise DemoError(f"Ma phong {code} da ton tai.")
        r["code"] = code

    # ------------------------------------------------------------ bảng
    def select(self, table, columns="*", eq=None, order=None, desc=False, limit=None, ilike=None):
        if table == "v_room_board":
            rows = self.room_board()
        elif table == "v_inventory":
            rows = self.inventory()
        elif table == "rate_plans":
            rows = [{"room_type": t, "rental_type": rt, "config": deepcopy(c), "effective_to": None}
                    for t, plans in self.s["rates"].items() for rt, c in plans.items()]
        elif table in ("customers", "stays", "deposits", "profiles"):
            rows = deepcopy(self.s.get(table, []))
        elif table == "customer_identity":
            rows = deepcopy(self.s["identity"])
        else:
            raise DemoError(f"Bang {table} chua co trong ban demo.")
        for k, v in (eq or {}).items():
            rows = [r for r in rows if r.get(k) == v]
        if ilike:
            col, pat = ilike
            needle = pat.strip("%").lower()
            rows = [r for r in rows if needle in str(r.get(col) or "").lower()]
        if order:
            rows.sort(key=lambda r: (r.get(order) is None, r.get(order)), reverse=desc)
        return rows[:limit] if limit else rows

    def insert(self, table, row):
        if table == "products":
            self._owner()
            if not str(row.get("name", "")).strip():
                raise DemoError("Ten san pham khong duoc de trong.")
            self.s["seq"]["prod"] += 1
            new = {"product_id": self.s["seq"]["prod"], "category": "khac", "selling_price": 0, "purchase_price": 0,
                   "ton_kho": 0, "min_stock": 0, "is_active": True, **row}
            self.s["products"].append(new)
            return new
        if table != "customers":
            raise DemoError(f"Khong ghi duoc bang {table} trong ban demo.")
        self.s["seq"]["cust"] += 1
        new = {"id": self.s["seq"]["cust"], "is_blacklist": False, **row}
        self.s["customers"].append(new)
        return new

    def upsert(self, table, row):
        if table != "customer_identity":
            raise DemoError(f"Khong ghi duoc bang {table} trong ban demo.")
        self.s["identity"] = [x for x in self.s["identity"] if x["customer_id"] != row["customer_id"]] + [row]
        return [row]

    def update(self, table, row, eq):
        if table != "products":
            raise DemoError(f"Khong sua duoc bang {table} trong ban demo.")
        self._owner()
        pid = eq.get("id", eq.get("product_id"))
        pr = next((x for x in self.s["products"] if x["product_id"] == pid), None)
        if not pr:
            raise DemoError("San pham khong ton tai.")
        pr.update(row)
        return [pr]

"""Thiết lập ban đầu (chỉ chủ): bảng giá, đồ uống, phòng."""
from __future__ import annotations

import streamlit as st

from . import db
from .logic import RENTAL, ROOM_TYPE
from .pricing import MONEY_KEYS

LABELS = {
    "gia": "Giá (đồng)", "gia_gio_dau": "Giá giờ đầu (đồng)", "gia_gio_tiep": "Giá mỗi giờ tiếp theo (đồng)",
    "gia_moi_ngay": "Giá mỗi ngày (đồng)", "so_gio_toi_thieu": "Số giờ tối thiểu", "buoc_tinh_phut": "Bước tính (15/30/60 phút)",
    "an_han_phut": "Ân hạn (phút)", "phu_thu_qua_gio": "Phụ thu quá giờ dự kiến (đồng)",
    "gio_bat_dau": "Giờ bắt đầu (HH:MM)", "gio_ket_thuc": "Giờ kết thúc (HH:MM)", "cho_tre_phut": "Cho trễ (phút)",
    "phu_thu_tre_moi_gio": "Phụ thu trễ mỗi giờ (đồng)", "phi_tra_tre_moi_gio": "Phí trả trễ mỗi giờ (đồng)",
    "quy_tac_vuot": "Khi vượt giờ trả", "chinh_sach_tra_som": "Khách trả sớm", "so_ngay_toi_thieu": "Số ngày tối thiểu",
    "gio_nhan": "Giờ nhận (HH:MM)", "gio_tra": "Giờ trả (HH:MM)",
}
CHOICES = {"quy_tac_vuot": {"phu_thu_gio": "Phụ thu theo giờ", "chuyen_sang_ngay": "Tính thêm đêm"},
           "chinh_sach_tra_som": {"khong_hoan": "Không hoàn tiền", "hoan_theo_ngay": "Tính theo ngày thực"}}
CATEGORIES = {"nuoc_suoi": "Nước suối", "nuoc_ngot": "Nước ngọt", "tang_luc": "Nước tăng lực", "bia": "Bia",
              "tra": "Trà", "ca_phe": "Cà phê", "mi_snack": "Mì / snack", "khac": "Khác"}
UNITS = ["chai", "lon", "hop", "goi", "ly", "cai"]


def _valid_hm(v: str) -> bool:
    try:
        h, m = v.split(":")
        return 0 <= int(h) < 24 and 0 <= int(m) < 60
    except Exception:
        return False


def setup() -> None:
    st.header("Thiết lập")
    st.caption("Website mới chưa có giá và đồ uống. Nhập bảng giá trước khi nhận phòng, thêm đồ uống trước khi bán.")
    t1, t2, t3 = st.tabs(["Bảng giá", "Đồ uống", "Phòng"])
    with t1:
        _rates()
    with t2:
        _products()
    with t3:
        _rooms()


def _rates() -> None:
    c1, c2 = st.columns(2)
    rtype = c1.radio("Loại phòng", list(ROOM_TYPE), format_func=ROOM_TYPE.get, horizontal=True)
    rental = c2.selectbox("Loại thuê", list(RENTAL), format_func=RENTAL.get)
    rows = db.select("rate_plans", eq={"room_type": rtype, "rental_type": rental, "effective_to": None})
    cfg = dict(rows[0]["config"]) if rows else {}
    if not cfg:
        st.warning("Chưa có cấu hình cho loại thuê này.")
        return
    if rental == "ngay":
        st.info("Giờ bắt đầu = giờ nhận phòng thực tế. Giờ kết thúc do nhân viên nhập khi nhận phòng. "
                "Trả quá giờ kết thúc (sau thời gian cho trễ) thì tính phí trả trễ theo giờ.")
    new, errs = dict(cfg), []
    for k, v in cfg.items():
        label, key = LABELS.get(k, k), f"rate_{rtype}_{rental}_{k}"
        if k in CHOICES:
            opts = list(CHOICES[k])
            new[k] = st.radio(label, opts, index=opts.index(v) if v in opts else 0, format_func=CHOICES[k].get,
                              horizontal=True, key=key)
        elif isinstance(v, bool) or isinstance(v, list):
            continue                                    # bậc giảm giá…: giữ nguyên
        elif isinstance(v, str):
            new[k] = st.text_input(label, v, key=key)
            if not _valid_hm(new[k]):
                errs.append(f"{label}: nhập dạng HH:MM")
        else:
            new[k] = int(st.number_input(label, 0, 100_000_000, int(v), step=10000 if k in MONEY_KEYS else 1, key=key))
    for e in errs:
        st.error(e)
    if st.button("Lưu bảng giá", type="primary", disabled=bool(errs), key=f"save_{rtype}_{rental}"):
        try:
            db.rpc("fn_update_rate_plan", {"p_room_type": rtype, "p_rental_type": rental, "p_config": new})
            st.success("Đã lưu. Hoá đơn đã chốt vẫn dùng giá cũ.")
            st.rerun()
        except db.DBError as e:
            st.error(str(e))


def _products() -> None:
    prods = db.select("v_inventory", order="name")
    if prods:
        st.dataframe([{"Sản phẩm": p["name"], "Giá bán": p["selling_price"], "Giá nhập": p["purchase_price"],
                       "Tồn kho": p["ton_kho"], "Tồn tối thiểu": p["min_stock"]} for p in prods],
                     hide_index=True, use_container_width=True)
    else:
        st.info("Chưa có đồ uống nào. Thêm sản phẩm đầu tiên bên dưới.")
    with st.expander("Thêm sản phẩm", expanded=not prods):
        with st.form("add_prod", clear_on_submit=True):
            name = st.text_input("Tên sản phẩm *")
            c1, c2 = st.columns(2)
            cat = c1.selectbox("Nhóm", list(CATEGORIES), format_func=CATEGORIES.get)
            unit = c2.selectbox("Đơn vị", UNITS)
            sell = int(c1.number_input("Giá bán (đồng)", 0, 10_000_000, 0, step=1000))
            buy = int(c2.number_input("Giá nhập (đồng)", 0, 10_000_000, 0, step=1000))
            mn = int(c1.number_input("Tồn kho tối thiểu", 0, 1000, 5))
            go = st.form_submit_button("Thêm")
        if go:
            if not name.strip():
                st.error("Nhập tên sản phẩm.")
            else:
                try:
                    db.insert("products", {"name": name.strip(), "category": cat, "unit": unit,
                                           "selling_price": sell, "purchase_price": buy, "min_stock": mn})
                    st.rerun()
                except db.DBError as e:
                    st.error(str(e))
    if not prods:
        return
    st.subheader("Nhập kho / đổi giá bán")
    labels = {p["product_id"]: p["name"] for p in prods}
    pid = st.selectbox("Sản phẩm", list(labels), format_func=labels.get, key="stk_prod")
    cur = next(p for p in prods if p["product_id"] == pid)
    c1, c2, c3 = st.columns(3)
    qty = int(c1.number_input("Số lượng nhập", 0, 100000, 0, key="stk_qty"))
    cost = int(c2.number_input("Giá nhập (đồng)", 0, 10_000_000, int(cur["purchase_price"]), step=1000, key="stk_cost"))
    price = int(c3.number_input("Giá bán mới (đồng)", 0, 10_000_000, int(cur["selling_price"]), step=1000, key="stk_price"))
    if st.button("Lưu", type="primary", key="stk_save"):
        try:
            if qty > 0:
                db.rpc("fn_stock_transaction", {"p_product_id": pid, "p_kind": "nhap_kho", "p_quantity": qty,
                                                "p_unit_cost": cost or None})
            if price != cur["selling_price"]:
                db.update("products", {"selling_price": price}, {"id": pid})
            st.success("Đã lưu.")
            st.rerun()
        except db.DBError as e:
            st.error(str(e))


def _rooms() -> None:
    rooms = db.select("v_room_board", order="sort_order")
    st.dataframe([{"Phòng": r["code"], "Tầng": r["floor"], "Loại": ROOM_TYPE.get(r["room_type"]),
                   "Tối đa": r["max_guests"]} for r in rooms], hide_index=True, use_container_width=True)
    st.subheader("Đổi tên phòng")
    labels = {r["room_id"]: r["code"] for r in rooms}
    rid = st.selectbox("Phòng", list(labels), format_func=labels.get, key="rn_room")
    new = st.text_input("Tên mới", key="rn_new")
    if st.button("Đổi tên", disabled=not new.strip(), key="rn_go"):
        try:
            db.rpc("fn_rename_room", {"p_room_id": rid, "p_new_code": new.strip()})
            st.rerun()
        except db.DBError as e:
            st.error(str(e))
    st.subheader("Thêm phòng mới")
    with st.form("add_room", clear_on_submit=True):
        c1, c2, c3 = st.columns(3)
        code = c1.text_input("Mã phòng *")
        floor = int(c2.number_input("Tầng", 1, 20, 1))
        rtype = c3.selectbox("Loại", list(ROOM_TYPE), format_func=ROOM_TYPE.get)
        go = st.form_submit_button("Thêm phòng")
    if go:
        try:
            db.rpc("fn_add_room", {"p_code": code, "p_floor": floor, "p_room_type": rtype})
            st.rerun()
        except db.DBError as e:
            st.error(str(e))

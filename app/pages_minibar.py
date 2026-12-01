"""Bán đồ uống / mini-bar. Tồn kho và giá chốt do database xử lý."""
from __future__ import annotations

import pandas as pd
import streamlit as st

from . import db
from .fmt import vnd
from .logic import PAY_METHOD


def minibar() -> None:
    st.header("Đồ uống / Mini-bar")
    rooms = [r for r in db.select("v_room_board", order="sort_order") if r.get("stay_id")]
    if not rooms:
        st.info("Không có phòng nào đang có khách để bán đồ uống.")
        return
    rl = {r["stay_id"]: f"{r['code']} · {r['guest_name']}" for r in rooms}
    sid = st.selectbox("Phòng", list(rl), format_func=rl.get)
    room = next(r for r in rooms if r["stay_id"] == sid)
    settle = st.radio("Thanh toán", ["ghi_vao_hoa_don", "tra_ngay"], horizontal=True,
                      format_func=lambda x: "Ghi vào hoá đơn phòng" if x == "ghi_vao_hoa_don" else "Khách trả ngay")
    prods = [p for p in db.select("v_inventory", order="name") if p["is_active"]]
    if not prods:
        st.info("Chưa có đồ uống nào. Chủ vào mục **Thiết lập → Đồ uống** để thêm sản phẩm.")
        return
    cart = st.session_state.setdefault("cart", {})
    st.subheader("Sản phẩm")
    cols = st.columns(3)
    for i, p in enumerate(prods):
        with cols[i % 3], st.container(border=True):
            st.markdown(f"**{p['name']}**")
            st.caption(f"{vnd(p['selling_price'])} · tồn {p['ton_kho']}")
            if st.button("Thêm", key=f"add_{p['product_id']}", disabled=p["ton_kho"] <= cart.get(p["product_id"], 0)):
                cart[p["product_id"]] = cart.get(p["product_id"], 0) + 1
                st.rerun()
    st.subheader("Đơn hiện tại")
    if not cart:
        st.caption("Chưa chọn sản phẩm.")
        return
    byid = {p["product_id"]: p for p in prods}
    rows, total = [], 0
    for pid, q in list(cart.items()):
        p = byid[pid]
        amt = q * int(p["selling_price"])
        total += amt
        rows.append({"Sản phẩm": p["name"], "SL": q, "Đơn giá": vnd(p["selling_price"]), "Thành tiền": vnd(amt)})
    st.dataframe(pd.DataFrame(rows), hide_index=True, use_container_width=True)
    st.metric("Tổng", vnd(total))
    method, confirmed = "tien_mat", None
    if settle == "tra_ngay":
        method = st.radio("Hình thức thu", list(PAY_METHOD), format_func=PAY_METHOD.get, horizontal=True)
        if method != "tien_mat":
            confirmed = st.checkbox("Tôi đã thấy tiền vào tài khoản")
    c1, c2 = st.columns(2)
    if c1.button("Xoá đơn"):
        cart.clear()
        st.rerun()
    if c2.button("Xác nhận bán", type="primary"):
        try:
            items = [{"product_id": pid, "quantity": q} for pid, q in cart.items()]
            o = db.rpc("fn_create_service_order", {"p_room_id": room["room_id"], "p_items": items,
                                                   "p_stay_id": sid, "p_settlement": settle})
            oid = o["service_order_id"]
            res = db.rpc("fn_confirm_service_order", {"p_order_id": oid}) or {}
            if settle == "tra_ngay" and res.get("invoice_id"):
                db.rpc("fn_record_payment", {"p_invoice_id": res["invoice_id"], "p_amount": total,
                                             "p_method": method, "p_bank_confirmed": confirmed})
            cart.clear()
            st.success(f"Đã bán {vnd(total)} cho phòng {room['code']}.")
            if res.get("canh_bao_ton_kho"):
                st.warning("Có sản phẩm sắp hết hàng.")
        except db.DBError as e:
            st.error(str(e))

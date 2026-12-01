"""Nhận phòng và trả phòng. Giá, hoá đơn, cọc do database tính; trang này chỉ nhập liệu và hiển thị."""
from __future__ import annotations

import pandas as pd
import streamlit as st

from . import auth, db
from .fmt import combine, dtm, hm, now_vn, to_iso, vnd
from .logic import (PAY_METHOD, RENTAL, ROOM_TYPE, default_expected_out, price_lines,
                    validate_checkin, validate_discount)


def _price_hint(msg: str) -> str:
    low = msg.lower()
    return msg + " Chủ vào Thiết lập → Bảng giá để nhập." if "chưa" in low or "chua" in low else msg


def _price_table(price: dict) -> None:
    rows = price_lines(price)
    if rows:
        df = pd.DataFrame(rows)
        for c in ("Đơn giá", "Thành tiền"):
            df[c] = df[c].map(vnd)
        st.dataframe(df, hide_index=True, use_container_width=True)


# ---------------------------------------------------------------- Nhận phòng
def _customer_picker() -> int | None:
    q = st.text_input("Tìm khách (tên hoặc số điện thoại)", key="ci_q").strip()
    found = []
    if q:
        found = db.select("customers", "id,full_name,phone,is_blacklist", ilike=("full_name", f"%{q}%"), limit=15)
        if not found:
            found = db.select("customers", "id,full_name,phone,is_blacklist", ilike=("phone", f"%{q}%"), limit=15)
    cid = None
    if found:
        labels = {c["id"]: f"{c['full_name']} · {c.get('phone') or 'chưa có SĐT'}" for c in found}
        cid = st.selectbox("Chọn khách", list(labels), format_func=labels.get, key="ci_cust")
        if next(c for c in found if c["id"] == cid)["is_blacklist"]:
            st.error("Khách này đang trong danh sách đen. Hỏi chủ trước khi cho nhận phòng.")
    elif q:
        st.caption("Không tìm thấy. Thêm khách mới bên dưới.")
    new_id = st.session_state.get("ci_new_cust")
    if new_id:
        st.success(f"Đã thêm khách mới (mã {new_id}). Khách này sẽ được dùng để nhận phòng.")
        cid = new_id
    with st.expander("Thêm khách mới"):
        with st.form("new_cust", clear_on_submit=True):
            name = st.text_input("Họ và tên *")
            phone = st.text_input("Điện thoại")
            cat = st.radio("Phân loại", ["viet_nam", "nuoc_ngoai"], horizontal=True,
                           format_func=lambda x: "Việt Nam" if x == "viet_nam" else "Nước ngoài")
            doc = st.text_input("Số CCCD (12 số) / số hộ chiếu")
            addr = st.text_input("Địa chỉ thường trú")
            go = st.form_submit_button("Lưu khách")
        if go:
            if not name.strip():
                st.error("Nhập họ tên.")
            elif cat == "viet_nam" and doc and not (doc.isdigit() and len(doc) == 12):
                st.error("CCCD gồm đúng 12 chữ số.")
            else:
                try:
                    row = db.insert("customers", {"full_name": name.strip(), "phone": phone.strip() or None})
                    ident = {"customer_id": row["id"], "guest_category": cat, "address": addr or None}
                    ident["cccd_number" if cat == "viet_nam" else "passport_number"] = doc or None
                    try:
                        db.upsert("customer_identity", ident)
                    except db.DBError:
                        st.warning("Đã lưu khách, nhưng bạn chưa có quyền nhập giấy tờ. Nhờ chủ cấp quyền hoặc nhập sau.")
                    st.session_state["ci_new_cust"] = row["id"]
                    st.rerun()
                except db.DBError as e:
                    st.error(str(e))
    return cid


def checkin() -> None:
    st.header("Nhận phòng")
    free = [r for r in db.select("v_room_board", order="sort_order") if r["status"] == "trong" and not r["needs_cleaning"]]
    if not free:
        st.info("Hiện không có phòng trống đã dọn xong.")
        return
    labels = {r["room_id"]: f"{r['code']} · {ROOM_TYPE.get(r['room_type'])} · tối đa {r['max_guests']} khách" for r in free}
    rid = st.selectbox("Phòng", list(labels), format_func=labels.get)
    room = next(r for r in free if r["room_id"] == rid)
    rental = st.radio("Loại thuê", list(RENTAL), format_func=RENTAL.get, horizontal=True)
    now = now_vn()
    c1, c2 = st.columns(2)
    days = c1.number_input("Số ngày", 1, 60, 1) if rental in ("ngay", "dai_ngay") else 1
    hours = c1.number_input("Số giờ dự kiến", 1, 12, 2) if rental == "gio" else 2
    sug = default_expected_out(rental, now, days=int(days), hours=int(hours))
    st.caption("Giờ bắt đầu tính là giờ nhận phòng thực tế (bây giờ). Giờ kết thúc do nhân viên nhập; trả quá giờ này sẽ bị phụ thu trễ.")
    key = f"{rental}_{int(days)}_{int(hours)}"
    d_out = c1.date_input("Ngày kết thúc / trả dự kiến", sug.date(), key="ci_d_" + key)
    t_out = c2.time_input("Giờ kết thúc / trả dự kiến", sug.time().replace(second=0, microsecond=0), key="ci_t_" + key)
    exp = combine(d_out, t_out)
    guests = int(st.number_input("Số khách", 1, 10, 1))
    plate = st.text_input("Biển số xe (nếu có)")
    cid = _customer_picker()

    errs, warns = validate_checkin(now=now, expected_out=exp, guests=guests, max_guests=room["max_guests"], customer_id=cid)
    for w in warns:
        st.warning(w)
    price = None
    if not errs:
        try:
            price = db.rpc("fn_calc_price", {"p_room_id": rid, "p_rental_type": rental, "p_time_in": to_iso(now),
                                              "p_time_out": to_iso(exp), "p_guest_count": guests,
                                              "p_expected_out": to_iso(exp)})
        except db.DBError as e:
            errs.append(_price_hint(str(e)))
    if price and not price.get("ok", True):
        errs.append(_price_hint(price.get("message", "Chưa tính được giá.")))
        price = None
    if price:
        st.subheader("Tạm tính tiền phòng")
        _price_table(price)
        st.metric("Tạm tính", vnd(price.get("subtotal", 0)))
    for e in errs:
        st.error(e)
    if st.button("Xác nhận nhận phòng", type="primary", disabled=bool(errs) or price is None):
        try:
            res = db.rpc("fn_checkin", {"p_room_id": rid, "p_customer_id": cid, "p_rental_type": rental,
                                        "p_expected_out": to_iso(exp), "p_guest_count": guests,
                                        "p_vehicle_plate": plate or None})
            st.session_state.pop("ci_new_cust", None)
            st.success(f"Đã nhận phòng {room['code']}. Có {res.get('so_phieu_khai_bao', 1)} phiếu khai báo lưu trú cần xử lý.")
        except db.DBError as e:
            st.error(str(e))


# ---------------------------------------------------------------- Trả phòng
def checkout() -> None:
    st.header("Trả phòng")
    done = st.session_state.get("co_done")
    if done:
        _payment_step(done)
        return
    stays = [r for r in db.select("v_room_board", order="sort_order") if r.get("stay_id")]
    if not stays:
        st.info("Không có phòng nào đang có khách.")
        return
    labels = {r["stay_id"]: f"{r['code']} · {r['guest_name']} · nhận {dtm(r['actual_in'])}" for r in stays}
    sid = st.selectbox("Phòng đang ở", list(labels), format_func=labels.get)
    r = next(x for x in stays if x["stay_id"] == sid)
    stay = db.select("stays", "id,room_id,customer_id,rental_type,guest_count,rate_snapshot,expected_out", eq={"id": sid})[0]
    now = now_vn()
    st.write(f"Khách **{r['guest_name']}** · {RENTAL.get(r['rental_type'])} · nhận {dtm(r['actual_in'])} · "
             f"trả dự kiến {dtm(r['expected_out'])} · **trả thực tế {hm(now)}**")
    try:
        price = db.rpc("fn_calc_price", {"p_room_id": stay["room_id"], "p_rental_type": stay["rental_type"],
                                          "p_time_in": r["actual_in"], "p_time_out": to_iso(now),
                                          "p_guest_count": stay["guest_count"], "p_expected_out": stay["expected_out"],
                                          "p_rate_snapshot": stay["rate_snapshot"]})
    except db.DBError as e:
        st.error(str(e))
        return
    _price_table(price)
    room_sub = int(price.get("subtotal", 0))
    drinks = int(r.get("drinks_pending") or 0)
    deposits = db.select("deposits", "amount", eq={"customer_id": stay["customer_id"], "status": "dang_giu"})
    dep = sum(int(d["amount"]) for d in deposits)
    subtotal = room_sub + drinks
    c1, c2 = st.columns(2)
    disc = int(c1.number_input("Giảm giá (đồng)", 0, max(subtotal, 0), 0, step=10000))
    reason = c2.text_input("Lý do giảm giá (không bắt buộc)")
    use_dep = st.checkbox(f"Trừ tiền cọc đang giữ ({vnd(dep)})", value=dep > 0, disabled=dep == 0)
    err = validate_discount(disc, subtotal, is_owner=auth.is_owner())
    after = subtotal - disc
    deduct = min(dep, after) if use_dep else 0
    m = st.columns(4)
    m[0].metric("Tiền phòng", vnd(room_sub))
    m[1].metric("Đồ uống", vnd(drinks))
    m[2].metric("Giảm giá", vnd(-disc))
    m[3].metric("Khách phải trả", vnd(after - deduct))
    st.caption("Số trên là ước tính. Hệ thống chốt số chính thức khi bạn xác nhận.")
    if err:
        st.error(err)
    if st.button("Chốt hoá đơn & trả phòng", type="primary", disabled=bool(err)):
        try:
            res = db.rpc("fn_checkout", {"p_stay_id": sid, "p_discount": disc, "p_discount_reason": reason or None,
                                         "p_apply_deposit": bool(use_dep)})
            st.session_state["co_done"] = {"invoice_id": res["invoice_id"], "total": int(res["total"]),
                                           "room": r["code"], "guest": r["guest_name"]}
            st.rerun()
        except db.DBError as e:
            st.error(str(e))


def _payment_step(info: dict) -> None:
    st.success(f"Đã chốt hoá đơn phòng {info['room']} — {info['guest']}. Phòng chuyển sang đang dọn.")
    st.metric("Còn phải thu", vnd(info["total"]))
    if info["total"] > 0:
        amount = int(st.number_input("Số tiền nhận (đồng)", 0, info["total"], info["total"], step=10000))
        method = st.radio("Hình thức", list(PAY_METHOD), format_func=PAY_METHOD.get, horizontal=True)
        confirmed = None
        if method != "tien_mat":
            confirmed = st.checkbox("Tôi đã thấy tiền vào tài khoản", help="Chuyển khoản/QR chỉ tính là đã thu khi có người xác nhận.")
        if st.button("Ghi nhận thanh toán", type="primary", disabled=amount <= 0):
            try:
                db.rpc("fn_record_payment", {"p_invoice_id": info["invoice_id"], "p_amount": amount,
                                             "p_method": method, "p_bank_confirmed": confirmed})
                info["total"] -= amount if (method == "tien_mat" or confirmed) else 0
                st.success("Đã ghi nhận thanh toán.")
            except db.DBError as e:
                st.error(str(e))
    if st.button("Xong"):
        st.session_state.pop("co_done", None)
        st.rerun()

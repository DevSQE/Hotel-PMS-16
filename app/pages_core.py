"""Tổng quan, sơ đồ phòng."""
from __future__ import annotations

import streamlit as st

from . import auth, db
from .fmt import dtm, hm, vnd
from .logic import RENTAL, ROOM_STATUS, ROOM_TYPE

STATUS_ICON = {"trong": "🟢", "dang_thue": "🔵", "da_dat": "🟠", "dang_ve_sinh": "⚪", "bao_tri": "🔴"}


def dashboard() -> None:
    st.header("Tổng quan")
    d = db.rpc("fn_dashboard") or {}
    phong = d.get("phong", {})
    cols = st.columns(4)
    cols[0].metric("Tổng số phòng", phong.get("tong", "—"))
    cols[1].metric("Phòng trống", phong.get("trong", "—"))
    cols[2].metric("Đang thuê", phong.get("dang_thue", "—"))
    cols[3].metric("Đã đặt", phong.get("da_dat", "—"))
    vh = d.get("van_hanh", {})
    c = st.columns(3)
    c[0].metric("Nhận phòng hôm nay", vh.get("nhan_phong_hom_nay", 0))
    c[1].metric("Trả phòng hôm nay", vh.get("tra_phong_hom_nay", 0))
    c[2].metric("Đặt phòng 7 ngày tới", vh.get("dat_phong_7_ngay", 0))
    if auth.is_owner():
        hn = d.get("hom_nay", {})
        c = st.columns(4)
        c[0].metric("Doanh thu ghi nhận hôm nay", vnd(hn.get("doanh_thu_ghi_nhan", 0)))
        c[1].metric("Thực thu hôm nay", vnd(hn.get("thuc_thu", 0)))
        c[2].metric("Chi phí hôm nay", vnd(hn.get("chi_phi", 0)))
        c[3].metric("Công nợ phải thu", vnd(d.get("cong_no_tong", 0)))
        st.caption(f"Cọc đang giữ (không phải doanh thu): {vnd(d.get('coc_dang_giu', 0))}")
    lt = d.get("luu_tru", {})
    if lt.get("chua_khai") or lt.get("qua_han"):
        st.warning(f"Khai báo lưu trú: {lt.get('chua_khai', 0)} chưa khai, {lt.get('qua_han', 0)} quá hạn.")
    low = d.get("ton_kho_thap") or []
    if low:
        st.warning("Đồ uống sắp hết: " + ", ".join(f"{x['san_pham']} ({x['ton_kho']})" for x in low))


def room_board() -> None:
    st.header("Sơ đồ phòng")
    rows = db.select("v_room_board", order="sort_order")
    if not rows:
        st.info("Chưa có phòng nào. Chạy bộ SQL seed để tạo 16 phòng.")
        return
    f1, f2, f3 = st.columns(3)
    floors = sorted({r["floor"] for r in rows})
    fl = f1.multiselect("Tầng", floors, default=floors)
    stt = f2.multiselect("Trạng thái", list(ROOM_STATUS), default=list(ROOM_STATUS), format_func=ROOM_STATUS.get)
    q = f3.text_input("Tìm phòng / khách").strip().lower()
    shown = [r for r in rows if r["floor"] in fl and r["status"] in stt
             and (not q or q in r["code"].lower() or q in (r.get("guest_name") or "").lower())]
    n = 4
    for i in range(0, len(shown), n):
        cols = st.columns(n)
        for col, r in zip(cols, shown[i:i + n]):
            with col, st.container(border=True):
                st.markdown(f"**{STATUS_ICON[r['status']]} {r['code']}** · {ROOM_TYPE.get(r['room_type'])}")
                st.caption(ROOM_STATUS[r["status"]] + (" · cần dọn" if r["needs_cleaning"] else ""))
                if r.get("stay_id"):
                    st.write(r["guest_name"] or "—")
                    st.caption(f"{RENTAL.get(r['rental_type'], '')} · trả dự kiến {hm(r['expected_out'])}")
                    if r.get("drinks_pending"):
                        st.caption(f"Đồ uống chưa tính: {vnd(r['drinks_pending'])}")
                    if r.get("decl_pending"):
                        st.caption(f"⚠️ {r['decl_pending']} phiếu khai báo chưa xong")
                elif r.get("next_booking_in"):
                    st.caption(f"Đặt trước: {r['next_guest']} · {dtm(r['next_booking_in'])}")
                if st.button("Mở", key=f"open_{r['room_id']}", use_container_width=True):
                    st.session_state["room_sel"] = r["room_id"]
    sel = st.session_state.get("room_sel")
    room = next((r for r in rows if r["room_id"] == sel), None)
    if room:
        _room_panel(room)


def _room_panel(r: dict) -> None:
    st.divider()
    st.subheader(f"Phòng {r['code']} — {ROOM_STATUS[r['status']]}")
    if r.get("stay_id"):
        st.write(f"Khách: **{r['guest_name']}** · {r.get('guest_phone') or '—'}")
        st.write(f"Nhận lúc {dtm(r['actual_in'])} · trả dự kiến {dtm(r['expected_out'])}")
        st.info("Trả phòng ở mục **Trả phòng**, bán đồ uống ở mục **Đồ uống / Mini-bar**.")
        return
    st.caption("Đổi trạng thái thủ công (nhân viên chỉ đổi được trống ↔ đang dọn, bảo trì do chủ quyết định).")
    options = {k: v for k, v in ROOM_STATUS.items() if k in ("trong", "dang_ve_sinh", "bao_tri")}
    new = st.selectbox("Trạng thái mới", list(options), format_func=options.get,
                       index=list(options).index(r["status"]) if r["status"] in options else 0, key="rs_new")
    note = st.text_input("Ghi chú (nếu có)", key="rs_note")
    if st.button("Cập nhật trạng thái", type="primary") and new != r["status"]:
        try:
            db.rpc("fn_set_room_status", {"p_room_id": r["room_id"], "p_status": new, "p_note": note or None})
            st.success("Đã cập nhật.")
            st.rerun()
        except db.DBError as e:
            st.error(str(e))

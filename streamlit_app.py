"""Mini Hotel PMS 16 — ứng dụng Streamlit + Supabase.

Giao diện bằng Python; mọi quy tắc nghiệp vụ (giá, kho, hoá đơn, cọc, phân quyền)
nằm trong database (supabase/migrations) và được gọi qua RPC.
"""
import streamlit as st

from app import auth, db
from app.pages_core import dashboard, room_board
from app.pages_frontdesk import checkin, checkout
from app.pages_minibar import minibar
from app.pages_setup import setup
from app.pages_help import context_help, help_center

st.set_page_config(page_title="Mini Hotel PMS 16", page_icon="🏨", layout="wide")

PAGES = {
    "Tổng quan": dashboard,
    "Sơ đồ phòng": room_board,
    "Nhận phòng": checkin,
    "Trả phòng": checkout,
    "Đồ uống / Mini-bar": minibar,
}


def main() -> None:
    user = auth.current_user()
    if not user:
        auth.login_screen()
        return
    with st.sidebar:
        st.markdown("### 🏨 Mini Hotel PMS")
        st.caption(f"{user['full_name']} · {'Chủ' if user['role'] == 'owner' else 'Nhân viên'}")
        pages = dict(PAGES, **({"Thiết lập": setup} if auth.is_owner() else {}), **{"Hướng dẫn sử dụng": help_center})
        if st.session_state.get("nav") not in pages:
            st.session_state.pop("nav", None)
        page = st.radio("Mục", list(pages), label_visibility="collapsed", key="nav")
        if db.is_demo():
            st.caption("Chế độ demo · dữ liệu chỉ lưu trong phiên, tải lại trang sẽ xoá.")
        if st.button("Đăng xuất"):
            auth.sign_out()
            st.rerun()
    try:
        if page != "Hướng dẫn sử dụng":
            context_help(page)
        pages[page]()
    except db.DBError as e:
        st.error(str(e))


main()

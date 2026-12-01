"""Đăng nhập Supabase Auth (email + mật khẩu). Vai trò lấy từ database (profiles.role), không tin giao diện."""
from __future__ import annotations

import streamlit as st

from . import db


def current_user() -> dict | None:
    return st.session_state.get("user")


def is_owner() -> bool:
    u = current_user()
    return bool(u and u.get("role") == "owner")


def sign_in(email: str, password: str) -> None:
    try:
        res = db.client().auth.sign_in_with_password({"email": email.strip(), "password": password})
    except Exception as e:
        raise db.DBError("Sai email hoặc mật khẩu.") from e
    uid = res.user.id
    prof = db.select("profiles", "id,username,full_name,role,is_active,can_view_identity", eq={"id": uid})
    if not prof or not prof[0]["is_active"]:
        db.client().auth.sign_out()
        raise db.DBError("Tài khoản chưa được kích hoạt hoặc đã bị khoá.")
    st.session_state["user"] = prof[0]


def sign_out() -> None:
    try:
        db.client().auth.sign_out()
    finally:
        for k in list(st.session_state.keys()):
            del st.session_state[k]


def login_screen() -> None:
    st.markdown("<h2 style='margin-bottom:0'>Mini Hotel PMS</h2><p style='color:#64748B'>Đăng nhập để tiếp tục</p>",
                unsafe_allow_html=True)
    with st.form("login"):
        email = st.text_input("Email")
        pw = st.text_input("Mật khẩu", type="password")
        ok = st.form_submit_button("Đăng nhập", type="primary", use_container_width=True)
    if ok:
        if not email or not pw:
            st.error("Nhập email và mật khẩu.")
            return
        try:
            sign_in(email, pw)
            st.rerun()
        except db.DBError as e:
            st.error(str(e))

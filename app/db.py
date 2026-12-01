"""Kết nối Supabase. Mỗi phiên trình duyệt có client riêng (không dùng chung token giữa người dùng)."""
from __future__ import annotations

import streamlit as st
from supabase import Client, create_client


class DBError(Exception):
    """Lỗi từ database, đã đổi thành thông báo tiếng Việt/ngắn gọn."""


def is_demo() -> bool:
    """Chưa cấu hình Supabase -> chạy bản demo với dữ liệu mẫu trong bộ nhớ."""
    try:
        return not (st.secrets["supabase"]["url"] and st.secrets["supabase"]["anon_key"])
    except Exception:
        return True


def _demo():
    from .demo_store import DemoDB, seed
    state = st.session_state.setdefault("demo_state", seed())
    role = (st.session_state.get("user") or {}).get("role", "owner")
    return DemoDB(state, role)


def _run_demo(method: str, *a, **kw):
    from .demo_store import DemoError
    try:
        return getattr(_demo(), method)(*a, **kw)
    except DemoError as e:
        raise DBError(str(e)) from e


def _cfg() -> tuple[str, str]:
    try:
        s = st.secrets["supabase"]
        return s["url"], s["anon_key"]
    except Exception as e:  # thiếu secrets
        raise DBError("Chưa cấu hình Supabase: thêm [supabase] url và anon_key vào Secrets.") from e


def client() -> Client:
    if "sb" not in st.session_state:
        url, key = _cfg()
        st.session_state["sb"] = create_client(url, key)
    return st.session_state["sb"]


def friendly(e: Exception) -> str:
    """Lấy thông điệp từ lỗi PostgREST (RAISE EXCEPTION trong SQL)."""
    msg = getattr(e, "message", None)
    if not msg and e.args and isinstance(e.args[0], dict):
        msg = e.args[0].get("message")
    return str(msg or e)


def rpc(name: str, params: dict | None = None):
    if is_demo():
        return _run_demo("rpc", name, params or {})
    try:
        return client().rpc(name, params or {}).execute().data
    except Exception as e:
        raise DBError(friendly(e)) from e


def select(table: str, columns: str = "*", *, eq: dict | None = None, order: str | None = None,
           desc: bool = False, limit: int | None = None, ilike: tuple[str, str] | None = None):
    if is_demo():
        return _run_demo("select", table, columns, eq=eq, order=order, desc=desc, limit=limit, ilike=ilike)
    try:
        q = client().table(table).select(columns)
        for k, v in (eq or {}).items():
            q = q.is_(k, "null") if v is None else q.eq(k, v)
        if ilike:
            q = q.ilike(ilike[0], ilike[1])
        if order:
            q = q.order(order, desc=desc)
        if limit:
            q = q.limit(limit)
        return q.execute().data or []
    except Exception as e:
        raise DBError(friendly(e)) from e


def insert(table: str, row: dict):
    if is_demo():
        return _run_demo("insert", table, row)
    try:
        res = client().table(table).insert(row).execute().data
        return res[0] if res else None
    except Exception as e:
        raise DBError(friendly(e)) from e


def upsert(table: str, row: dict):
    if is_demo():
        return _run_demo("upsert", table, row)
    try:
        return client().table(table).upsert(row).execute().data
    except Exception as e:
        raise DBError(friendly(e)) from e


def update(table: str, row: dict, eq: dict):
    if is_demo():
        return _run_demo("update", table, row, eq)
    try:
        q = client().table(table).update(row)
        for k, v in eq.items():
            q = q.eq(k, v)
        return q.execute().data
    except Exception as e:
        raise DBError(friendly(e)) from e

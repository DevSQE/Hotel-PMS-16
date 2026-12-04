"""Hướng dẫn sử dụng: Help Center, FAQ, nút (?) theo màn hình, quản trị bài (chỉ Chủ)."""
from __future__ import annotations

import streamlit as st

from . import auth, db, help_store as hs
from .help_content import STATUS_LABEL, NO, OK, PART

STATUS_ICON = {OK: "✅", PART: "🟡", NO: "⛔"}
ROLE_LABEL = {"all": "Chủ và Nhân viên", "owner": "Chỉ Chủ"}


def open_article(slug: str) -> None:
    """Dùng làm on_click: chuyển sang trang Hướng dẫn và mở đúng bài."""
    st.session_state["help_open"] = slug
    st.session_state["nav"] = "Hướng dẫn sử dụng"


def _badge(a: dict) -> str:
    s = STATUS_ICON.get(a["status"], "") + " " + STATUS_LABEL.get(a["status"], "")
    return f"{s} · {ROLE_LABEL.get(a['roles'], '')}" + (" · ⭐ Quan trọng" if a.get("important") else "") + \
           ("" if a.get("published", True) else " · 🚫 Đang ẩn")


def render_article(a: dict, compact: bool = False) -> None:
    st.markdown(f"#### {a['title']}")
    st.caption(f"{_badge(a)} · phiên bản {a.get('version', 1)}")
    if a["status"] == NO:
        st.error("**Chưa được triển khai** — phần mềm hiện chưa có chức năng này.")
    elif a["status"] == PART:
        st.warning("**Triển khai một phần** — đọc kỹ mục Lưu ý để biết phần chưa có.")
    st.markdown(f"**Mục đích:** {a['purpose']}")
    if a.get("when"):
        st.markdown(f"**Khi nào cần làm:** {a['when']}")
    st.markdown(f"**Quyền cần có:** {ROLE_LABEL.get(a['roles'], '')}")
    if a["missing"]:
        st.markdown("**Các tác vụ chưa có:**")
        for m in a["missing"]:
            st.markdown(f"- ⛔ {m}")
    if a["prereq"]:
        st.markdown("**Điều kiện trước khi thực hiện:**")
        for p in a["prereq"]:
            st.markdown(f"- {p}")
    if a["steps"]:
        st.markdown("**Các bước thực hiện:**")
        n = 0
        for s in a["steps"]:
            if s.startswith("•"):
                st.markdown(f"    {s}")
            else:
                n += 1
                st.markdown(f"{n}. {s}")
    if a["fields"]:
        st.markdown("**Giải thích các trường dữ liệu:**")
        for k, v in a["fields"]:
            st.markdown(f"- **{k}**: {v}")
    if a["buttons"]:
        st.markdown("**Giải thích các nút:**")
        for k, v in a["buttons"]:
            st.markdown(f"- **{k}**: {v}")
    if a["expected"]:
        st.markdown("**Kết quả mong đợi:**")
        for e in a["expected"]:
            st.markdown(f"- {e}")
    if a["errors"]:
        st.markdown("**Lỗi thường gặp và cách xử lý:**")
        for e, f in a["errors"]:
            st.markdown(f"- {e} → {f}")
    for n in a["notes"]:
        st.info(f"**Lưu ý:** {n}")
    if a["checklist"] and not compact:
        st.markdown("**Checklist xác nhận hoàn thành:**")
        for i, c in enumerate(a["checklist"]):
            st.checkbox(c, key=f"chk_{a['slug']}_{i}")
        if st.button("Đánh dấu đã hoàn thành bài này", key=f"done_{a['slug']}"):
            try:
                db.rpc("fn_help_mark_progress", {"p_slug": a["slug"], "p_done": True})
                st.success("Đã ghi nhận.")
            except db.DBError as e:
                st.error(str(e))


def context_help(screen: str) -> None:
    """Nút (?) Hướng dẫn đặt đầu mỗi màn hình: mở đúng bài của màn hình đó."""
    arts = hs.screen_articles(screen, auth.is_owner())
    if not arts:
        return
    _, right = st.columns([6, 1])
    with right.popover("❓ Hướng dẫn", use_container_width=True):
        for a in arts:
            with st.expander(a["title"], expanded=len(arts) == 1):
                render_article(a, compact=True)
                st.button("Mở bài đầy đủ", key=f"full_{screen}_{a['slug']}", on_click=open_article, args=(a["slug"],))


def _card(a: dict, key: str) -> None:
    with st.container(border=True):
        c1, c2 = st.columns([5, 1])
        c1.markdown(f"**{a['title']}**")
        c1.caption(f"{_badge(a)}")
        c1.write(a["purpose"])
        c2.button("Xem", key=key, on_click=lambda s=a["slug"]: st.session_state.update(help_open=s))


def help_center() -> None:
    owner = auth.is_owner()
    st.header("Hướng dẫn sử dụng")
    arts = hs.load_articles(owner)
    slug = st.session_state.get("help_open")
    cur = next((a for a in arts if a["slug"] == slug), None)
    if cur:
        st.button("← Quay lại danh sách", on_click=lambda: st.session_state.pop("help_open", None))
        st.caption(f"Nhóm: {next(c[1] for c in hs.CATEGORIES if c[0] == cur['cat'])}")
        render_article(cur)
        rel = hs.related(cur, arts)
        if rel:
            st.markdown("**Hướng dẫn liên quan:**")
            for r in rel:
                st.button(r["title"], key=f"rel_{r['slug']}", on_click=lambda s=r["slug"]: st.session_state.update(help_open=s))
        return
    tabs = ["Tổng quan hướng dẫn", "Theo module", "Tác vụ thường dùng", "Câu hỏi thường gặp"] + (["Quản trị bài"] if owner else [])
    ts = st.tabs(tabs)
    with ts[0]:
        _home(arts, owner)
    with ts[1]:
        _by_module(arts)
    with ts[2]:
        for a in [x for x in arts if x.get("important") and x.get("published", True)]:
            _card(a, f"imp_{a['slug']}")
    with ts[3]:
        _faq(arts, owner)
    if owner:
        with ts[4]:
            _admin(arts)


def _home(arts: list[dict], owner: bool) -> None:
    q = st.text_input("🔍 Tìm hướng dẫn (ví dụ: trả phòng, khách gia hạn, tiền cọc, hủy booking, sai tồn kho)", key="help_q")
    c1, c2 = st.columns(2)
    cats = {c[0]: f"{c[0]}. {c[1]}" for c in hs.categories(arts)}
    sel = c1.selectbox("Lọc theo module", ["*"] + list(cats), format_func=lambda x: "Tất cả module" if x == "*" else cats[x], key="help_cat")
    role = "*"
    if owner:
        role = c2.selectbox("Lọc theo vai trò", ["*", "all", "owner"], key="help_role",
                            format_func=lambda x: {"*": "Tất cả", "all": "Chủ và Nhân viên", "owner": "Chỉ Chủ"}[x])
    pool = [a for a in arts if (sel == "*" or a["cat"] == sel) and (role == "*" or a["roles"] == role)]
    res = hs.search(q, pool)
    if q and not res:
        st.warning("Không tìm thấy hướng dẫn phù hợp. Thử từ khoá ngắn hơn hoặc bỏ bộ lọc.")
        return
    st.caption(f"{len(res)} hướng dẫn")
    for a in res[:40]:
        _card(a, f"res_{a['slug']}")
    if q:
        sug = [f for f in hs.faq(owner) if hs.search(q, [{"title": f[0], "keywords": f[2], "purpose": f[1]}])]
        for f in sug[:3]:
            st.info(f"**{f[0]}** {f[1]}")


def _by_module(arts: list[dict]) -> None:
    for cid, name, desc in hs.categories(arts):
        with st.expander(f"{cid}. {name}"):
            st.caption(desc)
            for a in [x for x in arts if x["cat"] == cid]:
                _card(a, f"mod_{a['slug']}")


def _faq(arts: list[dict], owner: bool) -> None:
    for q, ans, _kw, slug, _r in hs.faq(owner):
        with st.expander(q):
            st.write(ans)
            if any(a["slug"] == slug for a in arts):
                st.button("Xem hướng dẫn liên quan", key=f"faq_{slug}_{q[:12]}", on_click=lambda s=slug: st.session_state.update(help_open=s))


def _lines(v) -> str:
    return "\n".join(v)


def _admin(arts: list[dict]) -> None:
    st.caption("Chỉ Chủ được sửa nội dung hướng dẫn chính thức. Bản sửa được lưu vào database và ghi đè bản gốc.")
    titles = {a["slug"]: f"{a['cat']} · {a['title']}" for a in arts}
    pick = st.selectbox("Chọn bài để sửa", ["__new__"] + list(titles), format_func=lambda s: "➕ Tạo bài mới" if s == "__new__" else titles[s], key="adm_pick")
    base = next((a for a in arts if a["slug"] == pick), None) or {
        "slug": "", "cat": "A", "title": "", "purpose": "", "when": "", "roles": "all", "prereq": [], "steps": [], "expected": [],
        "errors": [], "notes": [], "checklist": [], "status": OK, "keywords": "", "screen": None, "important": False,
        "fields": [], "buttons": [], "missing": [], "order": 0, "version": 0, "published": True}
    k = f"adm_{pick}"
    with st.form(k):
        slug = st.text_input("Mã bài (slug, không dấu, không đổi sau khi tạo)", base["slug"], disabled=bool(base["slug"]))
        cat = st.selectbox("Module", [c[0] for c in hs.CATEGORIES], index=[c[0] for c in hs.CATEGORIES].index(base["cat"]),
                           format_func=lambda x: f"{x}. {next(c[1] for c in hs.CATEGORIES if c[0] == x)}")
        title = st.text_input("Tiêu đề *", base["title"])
        purpose = st.text_area("Mục đích *", base["purpose"])
        when = st.text_input("Khi nào cần làm", base.get("when", ""))
        steps = st.text_area("Các bước (mỗi dòng một bước — thứ tự dòng là thứ tự bước)", _lines(base["steps"]), height=200)
        prereq = st.text_area("Điều kiện trước (mỗi dòng một ý)", _lines(base["prereq"]))
        expected = st.text_area("Kết quả mong đợi (mỗi dòng một ý)", _lines(base["expected"]))
        errors = st.text_area("Lỗi thường gặp (mỗi dòng: lỗi | cách xử lý)", _lines(f"{e} | {f}" for e, f in base["errors"]))
        notes = st.text_area("Lưu ý / cảnh báo (mỗi dòng một ý)", _lines(base["notes"]))
        checklist = st.text_area("Checklist (mỗi dòng một ý)", _lines(base["checklist"]))
        keywords = st.text_input("Từ khoá tìm kiếm", base.get("keywords", ""))
        c1, c2, c3, c4 = st.columns(4)
        roles = c1.selectbox("Hiển thị cho", ["all", "owner"], index=["all", "owner"].index(base["roles"]), format_func=ROLE_LABEL.get)
        status = c2.selectbox("Mức triển khai", [OK, PART, NO], index=[OK, PART, NO].index(base["status"]), format_func=STATUS_LABEL.get)
        published = c3.selectbox("Trạng thái", [True, False], index=0 if base.get("published", True) else 1, format_func=lambda x: "Đã xuất bản" if x else "Ẩn")
        important = c4.checkbox("Quan trọng", base.get("important", False))
        go = st.form_submit_button("Lưu (tăng phiên bản)", type="primary")
    if not go:
        return
    if not (slug.strip() and title.strip() and purpose.strip()):
        st.error("Cần nhập mã bài, tiêu đề và mục đích.")
        return
    errs = []
    for line in [x for x in errors.splitlines() if x.strip()]:
        e, _, f = line.partition("|")
        errs.append((e.strip(), f.strip()))
    split = lambda t: [x.strip() for x in t.splitlines() if x.strip()]
    art = {**base, "slug": slug.strip(), "cat": cat, "title": title.strip(), "purpose": purpose.strip(), "when": when.strip(),
           "steps": split(steps), "prereq": split(prereq), "expected": split(expected), "errors": errs, "notes": split(notes),
           "checklist": split(checklist), "keywords": keywords, "roles": roles, "status": status, "published": published,
           "important": important}
    try:
        res = hs.save_article(art)
        st.success(f"Đã lưu — phiên bản {res.get('version')}.")
        st.rerun()
    except db.DBError as e:
        st.error(str(e))

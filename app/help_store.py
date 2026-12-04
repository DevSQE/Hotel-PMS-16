"""Nạp, lọc, tìm kiếm hướng dẫn. Bản gốc nằm ở help_content.py; bản sửa của Chủ lưu ở database
(bảng help_*) và ghi đè bản gốc theo `slug`. Phân quyền được áp ở 2 lớp: RLS (database) và lọc ở đây."""
from __future__ import annotations

import re
import unicodedata

from . import db
from .help_content import ARTICLES, CATEGORIES, FAQ, SCREEN_HELP


def norm(text: str) -> str:
    t = unicodedata.normalize("NFD", (text or "").lower().replace("đ", "d"))
    return re.sub(r"[^a-z0-9 ]+", " ", "".join(c for c in t if unicodedata.category(c) != "Mn"))


def _overrides() -> tuple[list[dict], set]:
    try:
        res = db.rpc("fn_help_list") or {}
        return res.get("articles", []), set(res.get("suppressed", []))
    except db.DBError:
        return [], set()                            # chưa chạy migration help_*: dùng bản gốc


def load_articles(is_owner: bool) -> list[dict]:
    """Danh sách bài đang xem được: bản gốc + bản sửa của Chủ, đã lọc theo vai trò và trạng thái."""
    by_slug = {a["slug"]: dict(a) for a in ARTICLES}
    over, suppressed = _overrides()
    for o in over:
        base = by_slug.get(o["slug"], {})
        by_slug[o["slug"]] = {**base, **o}
    if not is_owner:
        for slug in suppressed:                     # Chủ đã ẩn / đặt chỉ-Chủ: không hiện cả bản gốc
            by_slug.pop(slug, None)
    out = []
    for a in by_slug.values():
        if is_owner:
            out.append(a)                           # Chủ thấy cả bài ẩn (để bật lại)
        elif a.get("published", True) and a.get("roles", "all") == "all":
            out.append(a)
    return sorted(out, key=lambda a: (a["cat"], a.get("order", 0), a["title"]))


def get(slug: str, is_owner: bool) -> dict | None:
    return next((a for a in load_articles(is_owner) if a["slug"] == slug), None)


def faq(is_owner: bool) -> list[tuple]:
    return [f for f in FAQ if is_owner or f[4] == "all"]


def search(query: str, arts: list[dict]) -> list[dict]:
    words = [w for w in norm(query).split() if w]
    if not words:
        return arts
    scored = []
    for a in arts:
        title, kw = norm(a["title"]), norm(a.get("keywords", ""))
        body = norm(" ".join([a.get("purpose", ""), a.get("when", "")] + [str(s) for s in a.get("steps", [])]
                             + [x for pair in a.get("errors", []) for x in pair] + list(a.get("notes", []))
                             + list(a.get("missing", []))))
        tt, kt, bt = set(title.split()), set(kw.split()), set(body.split())
        score, ok = 0, True
        for w in words:
            sc = (5 if w in tt else 0) + (4 if w in kt else 0) + (1 if w in bt else 0)
            ok = ok and sc > 0
            score += sc
        phrase = " ".join(words)
        score += (8 if f" {phrase} " in f" {title} " else 0) + (6 if f" {phrase} " in f" {kw} " else 0)
        if ok:
            scored.append((score - (6 if a.get("status") == "chua_trien_khai" else 0), a))
    return [a for _, a in sorted(scored, key=lambda t: -t[0])]


def related(a: dict, arts: list[dict], n: int = 3) -> list[dict]:
    kw = set(norm(a.get("keywords", "")).split())
    pool = [b for b in arts if b["slug"] != a["slug"] and b["cat"] == a["cat"]]
    pool += [b for b in arts if b["slug"] != a["slug"] and b["cat"] != a["cat"] and kw & set(norm(b.get("keywords", "")).split())]
    seen, out = set(), []
    for b in pool:
        if b["slug"] not in seen:
            seen.add(b["slug"]); out.append(b)
    return out[:n]


def screen_articles(screen: str, is_owner: bool) -> list[dict]:
    return [a for s in SCREEN_HELP.get(screen, []) if (a := get(s, is_owner)) and a.get("published", True)]


def categories(arts: list[dict]) -> list[tuple]:
    used = {a["cat"] for a in arts}
    return [c for c in CATEGORIES if c[0] in used]


def save_article(a: dict) -> dict:
    return db.rpc("fn_help_save_article", {"p_article": a})

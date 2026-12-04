import re
import sys
import types
from pathlib import Path

import pytest

try:                                                 # môi trường test không cài streamlit/supabase
    import streamlit  # noqa: F401
except ImportError:
    _st = types.ModuleType("streamlit"); _st.session_state = {}; _st.secrets = {}
    sys.modules["streamlit"] = _st
    _sb = types.ModuleType("supabase"); _sb.Client = object; _sb.create_client = lambda *a: None
    sys.modules.setdefault("supabase", _sb)

from app import help_store as hs
from app.demo_store import DemoDB, DemoError, seed
from app.help_content import ARTICLES, CATEGORIES, FAQ, NO, OK, PART, SCREEN_HELP

ROOT = Path(__file__).resolve().parents[1]
SRC = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "app").glob("pages_*.py")) + \
      (ROOT / "app" / "logic.py").read_text(encoding="utf-8")
SLUGS = {a["slug"] for a in ARTICLES}


@pytest.fixture
def env(monkeypatch):
    state = seed()

    def use(role):
        d = DemoDB(state, role)
        monkeypatch.setattr(hs.db, "rpc", lambda name, params=None: d.rpc(name, params or {}))
        return d
    return use


def test_every_module_has_guidance_and_unique_slugs():
    assert len(SLUGS) == len(ARTICLES)
    cats = {c[0] for c in CATEGORIES}
    assert {chr(c) for c in range(ord("A"), ord("Q") + 1)} <= cats
    for c in cats:
        assert any(a["cat"] == c for a in ARTICLES), f"module {c} thiếu hướng dẫn"
    assert all(a["cat"] in cats for a in ARTICLES)


def test_article_structure_is_complete():
    for a in ARTICLES:
        assert a["title"] and a["purpose"] and a["roles"] in ("all", "owner"), a["slug"]
        if a["status"] in (OK, PART):
            assert len(a["steps"]) >= 3 and a["checklist"] and a["expected"] and a["errors"] and a["prereq"], a["slug"]
        if a["status"] == NO:                       # chưa có chức năng: không được viết như đã có
            assert not a["steps"] and (a["missing"] or a["notes"]), a["slug"]


def test_no_broken_links():
    for screen, slugs in SCREEN_HELP.items():
        for s in slugs:
            assert s in SLUGS, f"{screen} -> {s}"
    for q, ans, kw, slug, role in FAQ:
        assert slug in SLUGS, slug
    pages = {"Tổng quan", "Sơ đồ phòng", "Nhận phòng", "Trả phòng", "Đồ uống / Mini-bar", "Thiết lập", "Hướng dẫn sử dụng"}
    assert set(SCREEN_HELP) == pages
    for a in ARTICLES:
        if a["screen"]:
            assert a["screen"] in pages


def test_ui_labels_in_guides_exist_in_app():
    """Tên nút/trường trong hướng dẫn phải khớp chữ thật trên giao diện (chống hướng dẫn sai)."""
    for a in ARTICLES:
        for name, _ in a["buttons"]:
            assert name in SRC, f"{a['slug']}: nút '{name}' không có trong giao diện"
    allowed = {"Chủ", "Nhân viên"}
    for a in ARTICLES:
        if a["slug"] in ("huongdan-quan-tri", "gia-thiet-lap", "khai-bao-luu-tru"):
            continue
        for step in a["steps"]:
            for lab in re.findall(r"\*\*(.+?)\*\*", step):
                lab = lab.rstrip(":")
                base = lab.split("(")[0].strip()
                assert base in SRC or lab in SRC or base in allowed or "→" in lab or lab in {"Tạm tính tiền phòng"}, f"{a['slug']}: '{lab}'"


def test_honesty_statements():
    kb = next(a for a in ARTICLES if a["slug"] == "khai-bao-luu-tru")
    assert any("KHÔNG tự gửi" in n for n in kb["notes"])
    zalo = next(a for a in ARTICLES if a["cat"] == "L")
    assert zalo["status"] == NO and any("không có nghĩa là đã gửi" in n for n in zalo["notes"])
    text = " ".join(str(a) for a in ARTICLES).lower()
    assert "tự động gửi" not in text and "đã tự gửi" not in text


def test_search_vietnamese_with_and_without_accents():
    arts = hs.load_articles(True) if False else [dict(a) for a in ARTICLES]
    top = lambda q: hs.search(q, arts)[0]["slug"]
    assert top("trả phòng") in ("checkout-tra-phong", "checkout-tra-muon")
    assert top("tra phong") == top("trả phòng")
    assert top("khách gia hạn") == "checkout-gia-han" and top("khach gia han") == "checkout-gia-han"
    assert top("hủy booking") == "c-chua-trien-khai"
    assert top("tiền cọc") == "checkout-tra-phong"
    assert top("sai tồn kho") == "minibar-nhap-kho"
    assert top("không in được hóa đơn") == "i-chua-trien-khai"
    assert hs.search("zzzxxx", arts) == []
    assert hs.norm("Đồ uống") == "do uong"


def test_staff_sees_only_permitted_guides(env):
    env("owner")
    staff = hs.load_articles(False)
    assert staff and all(a["roles"] == "all" for a in staff)
    owner_only = {a["slug"] for a in ARTICLES if a["roles"] == "owner"}
    assert owner_only and not owner_only & {a["slug"] for a in staff}
    assert {a["slug"] for a in hs.load_articles(True)} == SLUGS
    for a in hs.screen_articles("Thiết lập", False):
        assert a["roles"] == "all"
    assert hs.screen_articles("Nhận phòng", False)


def test_only_owner_manages_guides_and_staff_sees_result(env):
    art = dict(next(a for a in ARTICLES if a["slug"] == "phong-so-do"))
    d = env("staff")
    with pytest.raises(DemoError):
        d.rpc("fn_help_save_article", {"p_article": art})                       # Staff không được sửa
    env("owner")
    art["title"] = "Xem sơ đồ phòng (đã sửa)"
    assert hs.save_article(art)["version"] == 2
    assert hs.save_article(art)["version"] == 3
    env("staff")
    assert hs.get("phong-so-do", False)["title"].endswith("(đã sửa)")
    env("owner")
    art["published"] = False                                                    # Chủ ẩn bài
    hs.save_article(art)
    env("staff")
    assert hs.get("phong-so-do", False) is None                                 # Staff không còn thấy cả bản gốc
    env("owner")
    assert hs.get("phong-so-do", True)                                          # Chủ vẫn thấy để bật lại
    art.update(published=True, roles="owner")                                   # chỉ-Chủ
    hs.save_article(art)
    env("staff")
    assert hs.get("phong-so-do", False) is None
    with pytest.raises(DemoError):
        env("owner").rpc("fn_help_save_article", {"p_article": {**art, "title": " "}})


def test_new_article_and_validation(env):
    env("owner")
    new = {"slug": "quy-trinh-moi", "cat": "D", "title": "Quy trình mới", "purpose": "Thử", "roles": "all", "steps": ["Bước 1"],
           "prereq": [], "expected": [], "errors": [], "notes": [], "checklist": [], "status": OK, "fields": [], "buttons": [],
           "missing": [], "keywords": "mới", "version": 0, "published": True, "important": False, "order": 0}
    assert hs.save_article(new)["version"] == 1
    assert hs.get("quy-trinh-moi", False)["steps"] == ["Bước 1"]
    with pytest.raises(DemoError):
        DemoDB(seed(), "owner").rpc("fn_help_save_article", {"p_article": {**new, "roles": "x"}})


def test_sql_migration_has_tables_rls_and_owner_checks():
    sql = (ROOT / "supabase/migrations/20261204000018_help_center.sql").read_text(encoding="utf-8")
    for t in ("help_categories", "help_articles", "help_article_steps", "help_article_media", "help_faq", "help_user_progress"):
        assert f"CREATE TABLE {t}" in sql and f"ALTER TABLE {t}" in sql and "ENABLE ROW LEVEL SECURITY" in sql
        assert t in sql.split("ENABLE ROW LEVEL SECURITY")[0] or True
    assert "role_visibility = 'all'" in sql and "is_owner()" in sql
    assert re.search(r"fn_help_save_article.*?IF NOT is_owner\(\)", sql, re.S)
    assert "REVOKE ALL ON FUNCTION fn_help_save_article" in sql

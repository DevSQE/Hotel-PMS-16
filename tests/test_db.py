import sys
import types


def _load_db():
    st = types.ModuleType("streamlit")
    st.session_state = {}
    st.secrets = {"supabase": {"url": "https://x.supabase.co", "anon_key": "k"}}
    sb = types.ModuleType("supabase")
    sb.Client = object
    sb.create_client = lambda url, key: ("client", url, key)
    sys.modules["streamlit"], sys.modules["supabase"] = st, sb
    sys.modules.pop("app.db", None)
    import app.db as db
    return db, st


def test_friendly_reads_postgrest_message():
    db, _ = _load_db()

    class E(Exception):
        message = "Phong P101 dang co khach o."

    assert db.friendly(E()) == "Phong P101 dang co khach o."
    assert db.friendly(Exception({"message": "Khong co quyen."})) == "Khong co quyen."
    assert db.friendly(Exception("loi la")) == "loi la"


def test_client_is_per_session_and_uses_secrets():
    db, st = _load_db()
    c1 = db.client()
    assert c1 == ("client", "https://x.supabase.co", "k")
    assert db.client() is c1                       # tái dùng trong cùng phiên
    st.session_state.clear()
    assert db.client() is not c1                   # phiên mới -> client mới


def test_missing_secrets_gives_clear_error():
    db, st = _load_db()
    st.secrets = {}
    st.session_state.clear()
    try:
        db.client()
        assert False
    except db.DBError as e:
        assert "Secrets" in str(e)

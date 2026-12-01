"""Mini Hotel PMS 16 — điểm vào cho Streamlit Community Cloud.

Nạp giao diện đã ghép (desktop/index.html) và hiển thị toàn màn hình.
Dữ liệu hiện là dữ liệu mẫu chạy trong trình duyệt, chưa lưu lên máy chủ.
"""
from pathlib import Path

import streamlit as st
import streamlit.components.v1 as components

st.set_page_config(page_title="Mini Hotel PMS 16", page_icon="🏨",
                   layout="wide", initial_sidebar_state="collapsed")
st.markdown(
    "<style>header,footer,#MainMenu{visibility:hidden;height:0}"
    ".block-container{padding:0!important;max-width:100%!important}</style>",
    unsafe_allow_html=True,
)

HTML = Path(__file__).parent / "desktop" / "index.html"
components.html(HTML.read_text(encoding="utf-8"), height=900, scrolling=True)

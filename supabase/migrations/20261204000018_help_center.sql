-- =====================================================================
-- Migration 18: Hướng dẫn sử dụng (Help Center)
-- Bản gốc nội dung nằm ở app/help_content.py; các bảng này lưu bài do Chủ
-- tạo/sửa (ghi đè bản gốc theo slug). Staff chỉ đọc bài đã xuất bản dành cho
-- tất cả; Chủ quản lý toàn bộ. Mọi thay đổi nội dung đi qua RPC kiểm tra Chủ.
-- =====================================================================

CREATE TABLE help_categories (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  description TEXT,
  sort_order  INT NOT NULL DEFAULT 0
);

CREATE TABLE help_articles (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  category_id     TEXT NOT NULL,
  slug            TEXT NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9][a-z0-9-]*$'),
  title           TEXT NOT NULL CHECK (length(btrim(title)) > 0),
  description     TEXT NOT NULL,                       -- mục đích
  role_visibility TEXT NOT NULL DEFAULT 'all' CHECK (role_visibility IN ('all', 'owner')),
  content         JSONB NOT NULL DEFAULT '{}'::jsonb,  -- when, prereq, expected, errors, notes, checklist, fields, buttons, keywords, screen, status
  sort_order      INT NOT NULL DEFAULT 0,
  status          TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'hidden')),
  is_important    BOOLEAN NOT NULL DEFAULT false,
  version         INT NOT NULL DEFAULT 1,
  created_by      UUID REFERENCES auth.users(id),
  updated_by      UUID REFERENCES auth.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_help_articles_cat ON help_articles (category_id, sort_order);

CREATE TABLE help_article_steps (
  id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  article_id BIGINT NOT NULL REFERENCES help_articles(id) ON DELETE CASCADE,
  step_no    INT NOT NULL,
  body       TEXT NOT NULL,
  UNIQUE (article_id, step_no)
);

CREATE TABLE help_article_media (
  id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  article_id BIGINT NOT NULL REFERENCES help_articles(id) ON DELETE CASCADE,
  url        TEXT NOT NULL,
  caption    TEXT,
  sort_order INT NOT NULL DEFAULT 0
);

CREATE TABLE help_faq (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  question        TEXT NOT NULL,
  answer          TEXT NOT NULL,
  keywords        TEXT,
  article_slug    TEXT,
  role_visibility TEXT NOT NULL DEFAULT 'all' CHECK (role_visibility IN ('all', 'owner')),
  sort_order      INT NOT NULL DEFAULT 0,
  status          TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('published', 'hidden')),
  version         INT NOT NULL DEFAULT 1,
  created_by      UUID REFERENCES auth.users(id),
  updated_by      UUID REFERENCES auth.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE help_user_progress (
  user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  article_slug TEXT NOT NULL,
  completed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, article_slug)
);

ALTER TABLE help_categories    ENABLE ROW LEVEL SECURITY;
ALTER TABLE help_articles      ENABLE ROW LEVEL SECURITY;
ALTER TABLE help_article_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE help_article_media ENABLE ROW LEVEL SECURITY;
ALTER TABLE help_faq           ENABLE ROW LEVEL SECURITY;
ALTER TABLE help_user_progress ENABLE ROW LEVEL SECURITY;

-- Đọc: Chủ thấy tất cả; Staff chỉ thấy bài đã xuất bản dành cho 'all'.
CREATE POLICY help_categories_read ON help_categories FOR SELECT USING (is_staff_or_owner());
CREATE POLICY help_articles_read ON help_articles FOR SELECT USING (
  is_owner() OR (is_staff_or_owner() AND status = 'published' AND role_visibility = 'all'));
CREATE POLICY help_steps_read ON help_article_steps FOR SELECT USING (
  EXISTS (SELECT 1 FROM help_articles a WHERE a.id = article_id));      -- RLS của help_articles áp dụng lại
CREATE POLICY help_media_read ON help_article_media FOR SELECT USING (
  EXISTS (SELECT 1 FROM help_articles a WHERE a.id = article_id));
CREATE POLICY help_faq_read ON help_faq FOR SELECT USING (
  is_owner() OR (is_staff_or_owner() AND status = 'published' AND role_visibility = 'all'));
-- Ghi trực tiếp: chỉ Chủ (giao diện dùng RPC bên dưới).
CREATE POLICY help_categories_write ON help_categories FOR ALL USING (is_owner()) WITH CHECK (is_owner());
CREATE POLICY help_articles_write   ON help_articles   FOR ALL USING (is_owner()) WITH CHECK (is_owner());
CREATE POLICY help_steps_write      ON help_article_steps FOR ALL USING (is_owner()) WITH CHECK (is_owner());
CREATE POLICY help_media_write      ON help_article_media FOR ALL USING (is_owner()) WITH CHECK (is_owner());
CREATE POLICY help_faq_write        ON help_faq        FOR ALL USING (is_owner()) WITH CHECK (is_owner());
-- Tiến độ: mỗi người chỉ thấy/ghi của chính mình.
CREATE POLICY help_progress_own ON help_user_progress FOR ALL
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Slug bị ẩn / chỉ-Chủ: Staff không đọc được dòng đó (RLS) nhưng phải biết để không hiện bản gốc.
CREATE OR REPLACE FUNCTION fn_help_suppressed()
RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
  SELECT CASE WHEN is_staff_or_owner() THEN COALESCE((SELECT jsonb_agg(slug) FROM help_articles
           WHERE status <> 'published' OR role_visibility <> 'all'), '[]'::jsonb) ELSE '[]'::jsonb END;
$$;

-- Danh sách bài (SECURITY INVOKER: RLS quyết định ai thấy bài nào).
CREATE OR REPLACE FUNCTION fn_help_list()
RETURNS JSONB LANGUAGE sql STABLE SECURITY INVOKER SET search_path = public, pg_temp AS $$
  SELECT jsonb_build_object('suppressed', fn_help_suppressed(), 'articles', COALESCE(jsonb_agg(
    a.content || jsonb_build_object(
      'slug', a.slug, 'cat', a.category_id, 'title', a.title, 'purpose', a.description,
      'roles', a.role_visibility, 'published', a.status = 'published', 'important', a.is_important,
      'version', a.version, 'order', a.sort_order,
      'steps', COALESCE((SELECT jsonb_agg(s.body ORDER BY s.step_no) FROM help_article_steps s WHERE s.article_id = a.id), '[]'::jsonb))
    ORDER BY a.category_id, a.sort_order), '[]'::jsonb))
  FROM help_articles a;
$$;

-- Lưu bài: chỉ Chủ; tự tăng phiên bản; thay toàn bộ các bước.
CREATE OR REPLACE FUNCTION fn_help_save_article(p_article JSONB)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_slug TEXT := btrim(p_article->>'slug');
  v_id BIGINT; v_ver INT; v_i INT := 0; v_step TEXT;
  v_content JSONB;
BEGIN
  IF NOT is_owner() THEN RAISE EXCEPTION 'Chi chu nha nghi duoc sua noi dung huong dan.'; END IF;
  IF v_slug IS NULL OR v_slug !~ '^[a-z0-9][a-z0-9-]*$' THEN RAISE EXCEPTION 'Ma bai khong hop le.'; END IF;
  IF COALESCE(btrim(p_article->>'title'), '') = '' OR COALESCE(btrim(p_article->>'purpose'), '') = '' THEN
    RAISE EXCEPTION 'Can tieu de va muc dich.';
  END IF;
  IF COALESCE(p_article->>'roles', 'all') NOT IN ('all', 'owner') THEN RAISE EXCEPTION 'Vai tro hien thi khong hop le.'; END IF;
  v_content := p_article - ARRAY['slug','cat','title','purpose','roles','published','important','version','order','steps'];

  SELECT id, version + 1 INTO v_id, v_ver FROM help_articles WHERE slug = v_slug FOR UPDATE;
  IF v_id IS NULL THEN
    v_ver := COALESCE((p_article->>'version')::INT, 0) + 1;
    INSERT INTO help_articles (category_id, slug, title, description, role_visibility, content, sort_order,
                               status, is_important, version, created_by, updated_by)
    VALUES (p_article->>'cat', v_slug, btrim(p_article->>'title'), btrim(p_article->>'purpose'),
            COALESCE(p_article->>'roles', 'all'), v_content, COALESCE((p_article->>'order')::INT, 0),
            CASE WHEN COALESCE((p_article->>'published')::BOOLEAN, true) THEN 'published' ELSE 'hidden' END,
            COALESCE((p_article->>'important')::BOOLEAN, false), v_ver, auth.uid(), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    UPDATE help_articles SET category_id = p_article->>'cat', title = btrim(p_article->>'title'),
           description = btrim(p_article->>'purpose'), role_visibility = COALESCE(p_article->>'roles', 'all'),
           content = v_content, sort_order = COALESCE((p_article->>'order')::INT, sort_order),
           status = CASE WHEN COALESCE((p_article->>'published')::BOOLEAN, true) THEN 'published' ELSE 'hidden' END,
           is_important = COALESCE((p_article->>'important')::BOOLEAN, false),
           version = v_ver, updated_by = auth.uid(), updated_at = now()
     WHERE id = v_id;
    DELETE FROM help_article_steps WHERE article_id = v_id;
  END IF;
  FOR v_step IN SELECT jsonb_array_elements_text(COALESCE(p_article->'steps', '[]'::jsonb)) LOOP
    v_i := v_i + 1;
    INSERT INTO help_article_steps (article_id, step_no, body) VALUES (v_id, v_i, v_step);
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'slug', v_slug, 'version', v_ver);
END $$;

CREATE OR REPLACE FUNCTION fn_help_mark_progress(p_slug TEXT, p_done BOOLEAN DEFAULT true)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT is_staff_or_owner() THEN RAISE EXCEPTION 'Can dang nhap.'; END IF;
  IF p_done THEN
    INSERT INTO help_user_progress (user_id, article_slug) VALUES (auth.uid(), p_slug) ON CONFLICT DO NOTHING;
  ELSE
    DELETE FROM help_user_progress WHERE user_id = auth.uid() AND article_slug = p_slug;
  END IF;
  RETURN jsonb_build_object('ok', true);
END $$;

REVOKE ALL ON FUNCTION fn_help_save_article(JSONB), fn_help_mark_progress(TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION fn_help_list(), fn_help_suppressed(), fn_help_save_article(JSONB), fn_help_mark_progress(TEXT, BOOLEAN) TO authenticated;

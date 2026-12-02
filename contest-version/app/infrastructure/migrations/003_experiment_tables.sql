-- ============================================================
-- Migration 003: 実証実験向け追加テーブル
-- 実行日: 2026-07-02
-- 対象: RDS PostgreSQL (ehime-navi-db)
-- 追加: announcements, business_applications テーブル
--       + point_exchange_rules シードデータ
-- ============================================================

-- A1: お知らせテーブル
CREATE TABLE IF NOT EXISTS announcements (
  announcement_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id VARCHAR(50) NOT NULL DEFAULT 'tenant_ehime',
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  category VARCHAR(50) DEFAULT 'general'
    CHECK (category IN ('general', 'event', 'maintenance', 'urgent')),
  published_at TIMESTAMP,
  expires_at TIMESTAMP,
  is_published BOOLEAN NOT NULL DEFAULT false,
  created_by UUID REFERENCES users(user_id),
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_announcements_published
  ON announcements(is_published, published_at);
CREATE INDEX IF NOT EXISTS idx_announcements_tenant
  ON announcements(tenant_id);

COMMENT ON TABLE announcements IS
  'お知らせ記事。商工会管理で作成し、メインアプリで表示';

-- A2: 事業者申請テーブル
CREATE TABLE IF NOT EXISTS business_applications (
  application_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id VARCHAR(50) NOT NULL DEFAULT 'tenant_ehime',
  business_name VARCHAR(200) NOT NULL,
  representative_name VARCHAR(100) NOT NULL,
  phone VARCHAR(20),
  email VARCHAR(255),
  address VARCHAR(500),
  business_type VARCHAR(50),
  requested_tier VARCHAR(20) DEFAULT 'tier1',
  description TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  reviewed_by UUID REFERENCES users(user_id),
  reviewed_at TIMESTAMP,
  rejection_reason TEXT,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_business_applications_status
  ON business_applications(status);
CREATE INDEX IF NOT EXISTS idx_business_applications_tenant
  ON business_applications(tenant_id);

COMMENT ON TABLE business_applications IS
  '事業者申請。商工会管理で作成・審査する';

-- A3: ポイント交換ルールのシードデータ
INSERT INTO point_exchange_rules (name, required_points, category)
VALUES
  ('バス1日乗車券', 500, 'transport'),
  ('スポット10%割引券', 300, 'spot_discount'),
  ('AIおすすめ優先表示（1週間）', 200, 'premium_ai')
ON CONFLICT DO NOTHING;

-- A4: post_viewsテーブル（posts.jsのrecordViewが使用）
CREATE TABLE IF NOT EXISTS post_views (
  post_id UUID NOT NULL REFERENCES spot_posts(post_id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  created_at TIMESTAMP DEFAULT NOW(),
  UNIQUE (post_id, user_id)
);

-- A5: spot_postsにview_countカラム追加（なければ）
ALTER TABLE spot_posts
  ADD COLUMN IF NOT EXISTS view_count INTEGER NOT NULL DEFAULT 0;

-- ============================================================
-- 完了確認用
-- ============================================================
SELECT 'Migration 003 complete' AS status,
  (SELECT COUNT(*) FROM information_schema.tables
   WHERE table_name = 'announcements') AS announcements_exists,
  (SELECT COUNT(*) FROM information_schema.tables
   WHERE table_name = 'business_applications') AS applications_exists,
  (SELECT COUNT(*) FROM point_exchange_rules) AS exchange_rules_count;

-- A6: ユーザープロフィール嗜好テーブル（AIおすすめ用）
CREATE TABLE IF NOT EXISTS user_preferences (
  user_id UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
  family_members JSONB DEFAULT '[]',
  address VARCHAR(200),
  interests TEXT[] DEFAULT '{}',
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

COMMENT ON TABLE user_preferences IS
  'AIおすすめエンジン用。家族構成・住所・興味カテゴリ。Flutter設定画面から入力';

-- A7: spot_posts に動画投稿用カラム追加
ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS video_url VARCHAR(500);
ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS thumbnail_url VARCHAR(500);
ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS media_type VARCHAR(10) NOT NULL DEFAULT 'text';
ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS source_type VARCHAR(20) NOT NULL DEFAULT 'native';
ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS external_post_id VARCHAR(200);

CREATE UNIQUE INDEX IF NOT EXISTS idx_spot_posts_external_id
  ON spot_posts(external_post_id) WHERE external_post_id IS NOT NULL;

COMMENT ON COLUMN spot_posts.media_type IS 'text/image/video';
COMMENT ON COLUMN spot_posts.source_type IS 'native/instagram';
COMMENT ON COLUMN spot_posts.external_post_id IS 'Instagram等外部SNSの投稿ID（重複防止用）';


-- A8: posting_rights テーブル（発信権管理）
CREATE TABLE IF NOT EXISTS posting_rights (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  event_id UUID NOT NULL REFERENCES events(event_id),
  granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT NOW() + INTERVAL '7 days',
  is_consumed BOOLEAN NOT NULL DEFAULT false,
  consumed_at TIMESTAMPTZ,
  post_id UUID REFERENCES spot_posts(post_id),
  UNIQUE (user_id, event_id)
);
CREATE INDEX IF NOT EXISTS idx_posting_rights_user ON posting_rights(user_id);
CREATE INDEX IF NOT EXISTS idx_posting_rights_expires ON posting_rights(expires_at);


-- A9: daily_posting_tokens テーブル（事業者/メディア日次投稿権）
CREATE TABLE IF NOT EXISTS daily_posting_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  token_date DATE NOT NULL DEFAULT CURRENT_DATE,
  max_posts INTEGER NOT NULL,
  used_count INTEGER NOT NULL DEFAULT 0,
  UNIQUE (user_id, token_date)
);
CREATE INDEX IF NOT EXISTS idx_daily_tokens_user_date ON daily_posting_tokens(user_id, token_date);

COMMENT ON TABLE daily_posting_tokens IS
  '事業者/メディア日次投稿権。business=3回/日, media=5回/日。毎日0時JSTにused_countリセット（UPSERT方式）';

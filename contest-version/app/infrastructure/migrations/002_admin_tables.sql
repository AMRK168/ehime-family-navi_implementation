-- ============================================================
-- Migration 002: Admin系テーブル追加 + 認可レベル拡張
-- 実行日: 2026-07-02
-- 対象: RDS PostgreSQL (ehime-navi-db)
-- ============================================================

-- B1: usersテーブルに認可レベルカラムを追加
ALTER TABLE users ADD COLUMN IF NOT EXISTS auth_level INTEGER NOT NULL DEFAULT 0;
COMMENT ON COLUMN users.auth_level IS '認可レベル: 0=consumer, 1=business, 3=tenant_admin, 4=operator, 8=platform_admin, 9=super_admin';

-- B2: usersテーブルにテナントIDカラムを追加
ALTER TABLE users ADD COLUMN IF NOT EXISTS tenant_id VARCHAR(50) DEFAULT 'tenant_ehime';
COMMENT ON COLUMN users.tenant_id IS 'テナント（エリア）ID。横展開時に分離に使用';

-- 既存staffユーザーのauth_levelを更新
UPDATE users SET auth_level = 9 WHERE account_type = 'staff';
UPDATE users SET auth_level = 1 WHERE account_type = 'business';

-- インデックス
CREATE INDEX IF NOT EXISTS idx_users_auth_level ON users(auth_level);
CREATE INDEX IF NOT EXISTS idx_users_tenant_id ON users(tenant_id);

-- B3: 事業者テーブル
CREATE TABLE IF NOT EXISTS businesses (
  business_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id VARCHAR(50) NOT NULL DEFAULT 'tenant_ehime',
  name VARCHAR(200) NOT NULL,
  tier VARCHAR(20) NOT NULL DEFAULT 'tier1',
  area VARCHAR(100),
  address VARCHAR(500),
  status VARCHAR(20) NOT NULL DEFAULT 'active',
  registered_at TIMESTAMP DEFAULT NOW(),
  instagram_linked BOOLEAN DEFAULT false,
  last_sync_at TIMESTAMP,
  child_friendly_features TEXT[] DEFAULT '{}',
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_businesses_tenant ON businesses(tenant_id);
CREATE INDEX IF NOT EXISTS idx_businesses_status ON businesses(status);
CREATE INDEX IF NOT EXISTS idx_businesses_tier ON businesses(tier);

COMMENT ON TABLE businesses IS '事業者情報。商工会管理システムから管理される';

-- B4: 投稿通報テーブル
CREATE TABLE IF NOT EXISTS post_reports (
  id SERIAL PRIMARY KEY,
  post_id UUID NOT NULL REFERENCES spot_posts(post_id) ON DELETE CASCADE,
  reporter_user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  reason TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'pending',
  reviewed_at TIMESTAMP,
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_post_reports_status ON post_reports(status);
CREATE INDEX IF NOT EXISTS idx_post_reports_post ON post_reports(post_id);

COMMENT ON TABLE post_reports IS '投稿通報。商工会管理のモデレーション画面で使用';

-- B5: 通知スケジュールテーブル
CREATE TABLE IF NOT EXISTS notification_schedules (
  schedule_id SERIAL PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  type VARCHAR(50) NOT NULL,
  event_id UUID,
  scheduled_at TIMESTAMP NOT NULL,
  status VARCHAR(20) DEFAULT 'pending',
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notification_schedules_user ON notification_schedules(user_id);
CREATE INDEX IF NOT EXISTS idx_notification_schedules_status ON notification_schedules(status);

COMMENT ON TABLE notification_schedules IS '通知スケジュール。Flutter側のAwsNotificationServiceから使用';

-- B6: フィーチャーフラグテーブル（DB管理版）
CREATE TABLE IF NOT EXISTS feature_flags (
  key VARCHAR(100) PRIMARY KEY,
  label VARCHAR(200) NOT NULL,
  enabled BOOLEAN NOT NULL DEFAULT false,
  updated_at TIMESTAMP DEFAULT NOW(),
  updated_by VARCHAR(100)
);

-- 初期データ投入
INSERT INTO feature_flags (key, label, enabled, updated_by) VALUES
  ('enableSearchRedesign', '検索画面改修', true, 'system'),
  ('enableAiRecommendation', 'AIおすすめ通知', true, 'system'),
  ('enableMapSearch', '地図検索', true, 'system'),
  ('enableNotification', '通知機能', false, 'system'),
  ('enablePointExchange', 'ポイント交換', false, 'system'),
  ('enableLocaLens', 'LocaLens（SNS）', true, 'system'),
  ('enableWorkExperience', '職場体験マッチング', true, 'system'),
  ('enableGeneralGroups', '一般グループ', true, 'system'),
  ('enableCheckinSystem', 'チェックインシステム', true, 'system'),
  ('enableSpotPosts', '投稿機能', true, 'system')
ON CONFLICT (key) DO NOTHING;

COMMENT ON TABLE feature_flags IS 'フィーチャーフラグ。プラットフォーム管理システムから操作';

-- ============================================================
-- 完了確認用
-- ============================================================
SELECT 'Migration 002 complete' AS status,
       (SELECT COUNT(*) FROM feature_flags) AS feature_flags_count,
       (SELECT COUNT(*) FROM information_schema.columns WHERE table_name = 'users' AND column_name = 'auth_level') AS auth_level_added;

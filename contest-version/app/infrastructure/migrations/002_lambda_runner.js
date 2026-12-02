// ============================================================
// Migration 002 Runner
// AWSコンソールのLambda関数エディタにこの内容を貼り付けて
// テスト実行してください。
// ============================================================

const { Client } = require('pg');

exports.handler = async (event) => {
  const client = new Client({
    host: process.env.DB_HOST || 'ehime-navi-db-dev.clsee00awfqb.ap-northeast-1.rds.amazonaws.com',
    port: 5432,
    database: 'ehime_family_navi',
    user: 'ehime_navi_admin',
    password: process.env.DB_PASSWORD,
    ssl: { rejectUnauthorized: false },
  });

  try {
    await client.connect();
    console.log('Connected to database');

    const migration = `
BEGIN;

-- B1: usersテーブルに認可レベルカラムを追加
ALTER TABLE users ADD COLUMN IF NOT EXISTS auth_level INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS tenant_id VARCHAR(50) DEFAULT 'tenant_ehime';

-- 既存staffユーザーのauth_levelを更新
UPDATE users SET auth_level = 9 WHERE account_type = 'staff' AND auth_level = 0;
UPDATE users SET auth_level = 1 WHERE account_type = 'business' AND auth_level = 0;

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

-- B6: フィーチャーフラグテーブル
CREATE TABLE IF NOT EXISTS feature_flags (
  key VARCHAR(100) PRIMARY KEY,
  label VARCHAR(200) NOT NULL,
  enabled BOOLEAN NOT NULL DEFAULT false,
  updated_at TIMESTAMP DEFAULT NOW(),
  updated_by VARCHAR(100)
);

-- フィーチャーフラグ初期データ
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

COMMIT;
    `;

    await client.query(migration);
    console.log('Migration 002 completed successfully');

    // 確認クエリ
    const check1 = await client.query("SELECT column_name FROM information_schema.columns WHERE table_name = 'users' AND column_name = 'auth_level'");
    const check2 = await client.query("SELECT COUNT(*) AS cnt FROM feature_flags");
    const check3 = await client.query("SELECT table_name FROM information_schema.tables WHERE table_name IN ('businesses', 'post_reports', 'notification_schedules', 'feature_flags') ORDER BY table_name");

    return {
      statusCode: 200,
      body: JSON.stringify({
        message: 'Migration 002 completed',
        auth_level_column_exists: check1.rows.length > 0,
        feature_flags_count: parseInt(check2.rows[0].cnt),
        tables_created: check3.rows.map(r => r.table_name),
      }),
    };
  } catch (err) {
    console.error('Migration error:', err);
    return {
      statusCode: 500,
      body: JSON.stringify({ error: err.message, detail: err.detail || '' }),
    };
  } finally {
    await client.end();
  }
};

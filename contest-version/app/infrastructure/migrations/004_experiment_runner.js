// ============================================================
// Migration 004: 実証実験向けテーブル追加
// announcements, business_applications + exchange_rules seed
// deploy.bat完了後に run-migration.bat で実行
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

    // A1: お知らせテーブル
    await client.query(`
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
    `);

    await client.query(`
      CREATE INDEX IF NOT EXISTS idx_announcements_published
        ON announcements(is_published, published_at);
      CREATE INDEX IF NOT EXISTS idx_announcements_tenant
        ON announcements(tenant_id);
    `);
    console.log('announcements table created');

    // A2: 事業者申請テーブル
    await client.query(`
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
    `);

    await client.query(`
      CREATE INDEX IF NOT EXISTS idx_business_applications_status
        ON business_applications(status);
      CREATE INDEX IF NOT EXISTS idx_business_applications_tenant
        ON business_applications(tenant_id);
    `);
    console.log('business_applications table created');

    // A3: ポイント交換ルール シードデータ
    await client.query(`
      INSERT INTO point_exchange_rules (name, required_points, category)
      VALUES
        ('バス1日乗車券', 500, 'transport'),
        ('スポット10%割引券', 300, 'spot_discount'),
        ('AIおすすめ優先表示（1週間）', 200, 'premium_ai')
      ON CONFLICT DO NOTHING;
    `);
    console.log('exchange rules seed data inserted');

    // A4: notification_settingsにenabledカラム追加（なければ）
    await client.query(`
      ALTER TABLE notification_settings
        ADD COLUMN IF NOT EXISTS enabled BOOLEAN DEFAULT true;
    `);
    console.log('notification_settings.enabled column added');

    // A5: user_preferences テーブル（AIおすすめ用）
    await client.query(`
      CREATE TABLE IF NOT EXISTS user_preferences (
        user_id UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
        family_members JSONB DEFAULT '[]',
        address VARCHAR(200),
        interests TEXT[] DEFAULT '{}',
        updated_at TIMESTAMPTZ DEFAULT NOW()
      );
    `);
    console.log('user_preferences table created');

    // A6: spot_posts に動画投稿用カラム追加
    await client.query(`
      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS video_url VARCHAR(500);
      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS thumbnail_url VARCHAR(500);
      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS media_type VARCHAR(10) NOT NULL DEFAULT 'text';
      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS source_type VARCHAR(20) NOT NULL DEFAULT 'native';
      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS external_post_id VARCHAR(200);
    `);
    console.log('spot_posts media columns added');

    // A7: posting_rights テーブル（発信権管理）
    await client.query(`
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
    `);
    console.log('posting_rights table created');

    // A8: daily_posting_tokens テーブル（事業者/メディア日次投稿権）
    await client.query(`
      CREATE TABLE IF NOT EXISTS daily_posting_tokens (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
        token_date DATE NOT NULL DEFAULT CURRENT_DATE,
        max_posts INTEGER NOT NULL,
        used_count INTEGER NOT NULL DEFAULT 0,
        UNIQUE (user_id, token_date)
      );
      CREATE INDEX IF NOT EXISTS idx_daily_tokens_user_date ON daily_posting_tokens(user_id, token_date);
    `);
    console.log('daily_posting_tokens table created');

    // 確認
    const annCount = await client.query(
      "SELECT COUNT(*) AS cnt FROM information_schema.tables WHERE table_name = 'announcements'"
    );
    const appCount = await client.query(
      "SELECT COUNT(*) AS cnt FROM information_schema.tables WHERE table_name = 'business_applications'"
    );
    const rulesCount = await client.query(
      'SELECT COUNT(*) AS cnt FROM point_exchange_rules'
    );

    return {
      statusCode: 200,
      body: JSON.stringify({
        message: 'Migration 004 complete',
        announcements_table: annCount.rows[0].cnt > 0,
        business_applications_table: appCount.rows[0].cnt > 0,
        exchange_rules_count: parseInt(rulesCount.rows[0].cnt),
      }),
    };
  } catch (err) {
    console.error('Migration 004 error:', err);
    return {
      statusCode: 500,
      body: JSON.stringify({ error: err.message, detail: err.detail || '' }),
    };
  } finally {
    await client.end();
  }
};

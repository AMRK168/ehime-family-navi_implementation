// ============================================================
// Migration 003: Seed Data + post_views table
// deploy.bat完了後に run-migration.bat と同じ手順で実行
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

    // post_viewsテーブル + view_countカラム + トリガー
    await client.query(`
      CREATE TABLE IF NOT EXISTS post_views (
        post_id UUID NOT NULL REFERENCES spot_posts(post_id) ON DELETE CASCADE,
        user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
        viewed_at TIMESTAMP DEFAULT NOW(),
        PRIMARY KEY (post_id, user_id)
      );

      ALTER TABLE spot_posts ADD COLUMN IF NOT EXISTS view_count INTEGER NOT NULL DEFAULT 0;

      CREATE OR REPLACE FUNCTION trigger_update_view_count()
      RETURNS TRIGGER AS $$
      BEGIN
        UPDATE spot_posts SET view_count = view_count + 1 WHERE post_id = NEW.post_id;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;

      DROP TRIGGER IF EXISTS trg_post_views_count ON post_views;
      CREATE TRIGGER trg_post_views_count
        AFTER INSERT ON post_views
        FOR EACH ROW EXECUTE FUNCTION trigger_update_view_count();
    `);
    console.log('post_views table and trigger created');

    // event_sourcesテーブル（イベント参照元URL管理）
    await client.query(`
      CREATE TABLE IF NOT EXISTS event_sources (
        source_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        url VARCHAR(2000) NOT NULL,
        name VARCHAR(200) NOT NULL,
        source_type VARCHAR(50) NOT NULL DEFAULT 'html_scrape',
        is_active BOOLEAN DEFAULT true,
        last_scraped_at TIMESTAMP,
        last_status VARCHAR(20) DEFAULT 'pending',
        error_message TEXT,
        created_by VARCHAR(100),
        created_at TIMESTAMP DEFAULT NOW(),
        updated_at TIMESTAMP DEFAULT NOW()
      );

      CREATE INDEX IF NOT EXISTS idx_event_sources_active ON event_sources(is_active);

      ALTER TABLE events ADD COLUMN IF NOT EXISTS source_id UUID REFERENCES event_sources(source_id);
      ALTER TABLE events ADD COLUMN IF NOT EXISTS source_url VARCHAR(2000);
      ALTER TABLE events ADD COLUMN IF NOT EXISTS auto_imported BOOLEAN DEFAULT false;
      ALTER TABLE events ADD COLUMN IF NOT EXISTS last_synced_at TIMESTAMP;

      INSERT INTO event_sources (url, name, source_type, created_by) VALUES
        ('https://www.pref.ehime.jp/page/14990.html', '愛媛県公式 イベント情報', 'html_link_list', 'system'),
        ('https://www.iyokannet.jp/event/', 'いよ観ネット イベント一覧', 'html_scrape', 'system')
      ON CONFLICT DO NOTHING;
    `);
    console.log('event_sources table created with initial URLs');

    // Seed: users
    await client.query(`
      INSERT INTO users (user_id, display_name, email, account_type) VALUES
        ('user_001', 'お父さん', 'otousan@example.com', 'consumer'),
        ('user_002', 'みかんママ', 'mikan_mama@example.com', 'consumer'),
        ('user_003', 'アウトドアパパ', 'outdoor_papa@example.com', 'consumer'),
        ('user_004', '温泉好き太郎', 'onsen_taro@example.com', 'consumer'),
        ('user_005', '松山っ子', 'matsuyama_ko@example.com', 'consumer'),
        ('user_006', 'しまなみサイクリスト', 'shimanami_cyclist@example.com', 'consumer')
      ON CONFLICT (user_id) DO NOTHING;
    `);

    // Seed: sponsors
    await client.query(`
      INSERT INTO sponsors (sponsor_id, company_name, rank, enable_point_reward, region_id) VALUES
        ('sponsor_001', '伊予銀行', 'gold', true, 'ehime'),
        ('sponsor_002', '愛媛新聞社', 'silver', true, 'ehime'),
        ('sponsor_003', 'ダイキ株式会社', 'bronze', false, 'ehime')
      ON CONFLICT (sponsor_id) DO NOTHING;
    `);

    // Seed: events (16件)
    await client.query(`
      INSERT INTO events (event_id, title, description, category, sponsor_id, requires_reservation, date_time, latitude, longitude, address) VALUES
        ('evt_001', '新宮あじさい祭り', '約2万株のあじさいが咲き誇る新宮あじさいの里で開催されるお祭り。', 'アウトドア', NULL, false, '2026-06-13T00:00:00+09:00', 33.9667, 133.4833, '愛媛県四国中央市新宮町上山'),
        ('evt_002', '平家谷そうめん流し', '平家の落人伝説が残る渓谷で味わう夏の風物詩。', '体験イベント', NULL, false, '2026-07-01T00:00:00+09:00', 34.0500, 133.2000, '愛媛県今治市朝倉'),
        ('evt_003', 'とべ動物園「夜の動物園」', '夜のとべ動物園を探検する夏季限定イベント。', 'アトラクション', NULL, false, '2026-08-08T00:00:00+09:00', 33.7889, 132.7239, '愛媛県伊予郡砥部町上原町240'),
        ('evt_004', '松山港まつり三津浜花火大会', '松山港三津ふ頭から打ち上がる約9,000発の花火。', 'アトラクション', NULL, false, '2026-08-01T00:00:00+09:00', 33.8600, 132.7000, '愛媛県松山市三津ふ頭'),
        ('evt_005', '金曜ロードショーとジブリ展', 'ジブリ作品の世界を体感できる展覧会。', '芸術', NULL, true, '2026-06-20T00:00:00+09:00', 33.8389, 132.7617, '愛媛県松山市堀之内'),
        ('evt_006', 'みなと祭（おどり大会・花火大会）', '今治市最大の夏祭り。', '体験イベント', NULL, false, '2026-07-24T00:00:00+09:00', 34.0660, 132.9978, '愛媛県今治市'),
        ('evt_007', '大洲のうかい', '日本三大うかいの一つに数えられる伝統行事。', '体験イベント', NULL, true, '2026-07-15T00:00:00+09:00', 33.5000, 132.5500, '愛媛県大洲市大洲'),
        ('evt_008', '第61回松山野球拳おどり', '松山の夏の風物詩。飛び入り参加も可能。', '体験イベント', 'sponsor_001', false, '2026-08-07T00:00:00+09:00', 33.8390, 132.7660, '愛媛県松山市大街道・千舟町・堀之内'),
        ('evt_009', '第69回にいはま納涼花火大会', '新居浜市の夏を彩る約10,000発の花火大会。', 'アトラクション', NULL, false, '2026-07-31T00:00:00+09:00', 33.9600, 133.2800, '愛媛県新居浜市'),
        ('evt_010', '第19回書道パフォーマンス甲子園', '高校生が巨大な紙に書道パフォーマンスを披露する全国大会。', '芸術', NULL, true, '2026-08-02T00:00:00+09:00', 33.9800, 133.5500, '愛媛県四国中央市'),
        ('evt_011', '風早海まつり（納涼花火大会）', '松山市北条地区の鹿島海上で打ち上がる花火大会。', 'アトラクション', NULL, false, '2026-07-25T00:00:00+09:00', 33.9100, 132.7500, '愛媛県松山市北条地区'),
        ('evt_012', 'はたらく乗り物ワンダーランド', '消防車やショベルカーなど実物の働く乗り物を体験。', 'インドア', NULL, false, '2026-07-11T00:00:00+09:00', 33.9500, 133.3000, '愛媛県新居浜市大生院2133-2'),
        ('evt_013', '和霊大祭うわじま牛鬼まつり', '巨大な牛鬼が市内を練り歩く宇和島の伝統祭り。', '体験イベント', NULL, false, '2026-07-22T00:00:00+09:00', 33.2214, 132.5600, '愛媛県宇和島市'),
        ('evt_014', 'せとうちみなとマルシェ', '今治港で開催される地元グルメと雑貨のマルシェ。', 'アウトドア', NULL, false, '2026-07-12T00:00:00+09:00', 34.0660, 132.9978, '愛媛県今治市片原町1丁目'),
        ('evt_015', '南楽園全国風りんまつり', '日本各地の風鈴約3,000点が涼やかな音色を奏でるイベント。', 'アウトドア', NULL, false, '2026-06-27T00:00:00+09:00', 33.1300, 132.5800, '愛媛県宇和島市津島町近家甲1813'),
        ('evt_016', 'ガチャガチャ展', 'カプセルトイの歴史と魅力に迫る展覧会。', 'インドア', NULL, false, '2026-07-18T00:00:00+09:00', 33.3800, 132.5000, '愛媛県西予市宇和町卯之町4-11-2')
      ON CONFLICT (event_id) DO NOTHING;
    `);
    console.log('Seed data inserted');

    // 確認
    const evtCount = await client.query('SELECT COUNT(*) AS cnt FROM events');
    const viewsTable = await client.query("SELECT table_name FROM information_schema.tables WHERE table_name = 'post_views'");
    const sourcesCount = await client.query('SELECT COUNT(*) AS cnt FROM event_sources');

    return {
      statusCode: 200,
      body: JSON.stringify({
        message: 'Migration 003 complete',
        events_count: parseInt(evtCount.rows[0].cnt),
        post_views_table_exists: viewsTable.rows.length > 0,
        event_sources_count: parseInt(sourcesCount.rows[0].cnt),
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

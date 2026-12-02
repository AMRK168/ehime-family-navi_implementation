-- ============================================================================
-- 001_initial_schema.sql
-- えひめファミリーナビ - RDS PostgreSQL 初期スキーママイグレーション
-- 
-- 25テーブル（既存22 + 新規3テーブル）
-- UUID v4 主キー、FK制約、created_at/updated_at タイムスタンプ
-- pg_bigm 日本語全文検索、トリガー関数
-- ============================================================================

BEGIN;

-- ============================================================================
-- 拡張機能の有効化
-- ============================================================================

-- UUID生成
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 日本語全文検索（2-gram）
CREATE EXTENSION IF NOT EXISTS "pg_bigm";

-- ============================================================================
-- 共通トリガー関数: updated_at 自動更新
-- ============================================================================

CREATE OR REPLACE FUNCTION trigger_set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 1. users テーブル
-- ============================================================================

CREATE TABLE users (
  user_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name  VARCHAR(100) NOT NULL,
  email         VARCHAR(255) NOT NULL UNIQUE,
  account_type  VARCHAR(30) NOT NULL DEFAULT 'consumer'
                CHECK (account_type IN ('consumer', 'regional_business', 'special_business', 'education')),
  tier          VARCHAR(10) CHECK (tier IN ('tier1', 'tier2', 'tier3', 'tier4')),
  business_status VARCHAR(20) CHECK (business_status IN ('pending', 'approved', 'rejected')),
  account_mode  VARCHAR(20) NOT NULL DEFAULT 'personal'
                CHECK (account_mode IN ('personal', 'workplace')),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 2. user_profiles テーブル
-- ============================================================================

CREATE TABLE user_profiles (
  profile_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id            UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  account_mode       VARCHAR(20) NOT NULL DEFAULT 'personal'
                     CHECK (account_mode IN ('personal', 'workplace')),
  display_name       VARCHAR(100) NOT NULL,
  avatar_url         VARCHAR(500),
  bio                VARCHAR(100) NOT NULL DEFAULT '',
  show_posts_to_others BOOLEAN NOT NULL DEFAULT TRUE,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_user_profiles_updated_at
  BEFORE UPDATE ON user_profiles
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 3. user_settings テーブル
-- ============================================================================

CREATE TABLE user_settings (
  user_id                    UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
  color_theme                VARCHAR(20) NOT NULL DEFAULT 'mikan'
                             CHECK (color_theme IN ('mikan', 'blue', 'green', 'purple')),
  brightness                 VARCHAR(10) NOT NULL DEFAULT 'light'
                             CHECK (brightness IN ('light', 'dark')),
  default_checkin_method     VARCHAR(20) NOT NULL DEFAULT 'nfc_touch'
                             CHECK (default_checkin_method IN ('nfc_touch', 'qr_present')),
  nickname                   VARCHAR(50) NOT NULL DEFAULT '',
  region                     VARCHAR(100) NOT NULL DEFAULT '',
  welfare_company_name       VARCHAR(200),
  welfare_plan_name          VARCHAR(200),
  welfare_is_active          BOOLEAN DEFAULT FALSE,
  recommendation_frequency   VARCHAR(20) NOT NULL DEFAULT 'weekly'
                             CHECK (recommendation_frequency IN ('weekly', 'biweekly', 'off')),
  created_at                 TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                 TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_user_settings_updated_at
  BEFORE UPDATE ON user_settings
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 4. sponsors テーブル
-- ============================================================================

CREATE TABLE sponsors (
  sponsor_id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_name        VARCHAR(200) NOT NULL,
  rank                VARCHAR(10) NOT NULL CHECK (rank IN ('gold', 'silver', 'bronze')),
  enable_point_reward BOOLEAN NOT NULL DEFAULT FALSE,
  is_active           BOOLEAN NOT NULL DEFAULT TRUE,
  region_id           VARCHAR(50) NOT NULL,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_sponsors_updated_at
  BEFORE UPDATE ON sponsors
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 5. events テーブル（pg_bigm全文検索対応）
-- ============================================================================

CREATE TABLE events (
  event_id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title                 VARCHAR(200) NOT NULL,
  description           TEXT NOT NULL DEFAULT '',
  category              VARCHAR(50) NOT NULL,
  sponsor_id            UUID REFERENCES sponsors(sponsor_id) ON DELETE SET NULL,
  requires_reservation  BOOLEAN NOT NULL DEFAULT FALSE,
  date_time             TIMESTAMPTZ NOT NULL,
  latitude              DOUBLE PRECISION NOT NULL,
  longitude             DOUBLE PRECISION NOT NULL,
  address               VARCHAR(500),
  image_url             VARCHAR(500),
  reservation_url       VARCHAR(500),
  created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_events_updated_at
  BEFORE UPDATE ON events
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- 日本語全文検索インデックス（pg_bigm）
CREATE INDEX idx_events_title_bigm ON events USING gin (title gin_bigm_ops);
CREATE INDEX idx_events_description_bigm ON events USING gin (description gin_bigm_ops);

-- 地理検索用インデックス
CREATE INDEX idx_events_location ON events (latitude, longitude);

-- 日付検索用インデックス
CREATE INDEX idx_events_date_time ON events (date_time);

-- カテゴリフィルタ用インデックス
CREATE INDEX idx_events_category ON events (category);

-- ============================================================================
-- 6. groups テーブル
-- ============================================================================

CREATE TABLE groups (
  group_id    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  type        VARCHAR(20) NOT NULL CHECK (type IN ('family', 'general')),
  name        VARCHAR(50) NOT NULL CHECK (char_length(name) >= 1),
  admin_id    UUID REFERENCES users(user_id) ON DELETE SET NULL,
  invite_code VARCHAR(8) UNIQUE,
  status      VARCHAR(20) NOT NULL DEFAULT 'active'
              CHECK (status IN ('active', 'archived')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_groups_updated_at
  BEFORE UPDATE ON groups
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 7. group_members テーブル
-- ============================================================================

CREATE TABLE group_members (
  group_id    UUID NOT NULL REFERENCES groups(group_id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  rank        VARCHAR(20) NOT NULL DEFAULT 'member'
              CHECK (rank IN ('owner', 'admin', 'member', 'restricted', 'viewer')),
  workplace_role VARCHAR(20) CHECK (workplace_role IN ('admin', 'member', 'viewer')),
  allow_profile_view_from_below BOOLEAN NOT NULL DEFAULT FALSE,
  joined_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (group_id, user_id)
);

CREATE TRIGGER set_group_members_updated_at
  BEFORE UPDATE ON group_members
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 8. checkin_records テーブル
-- ============================================================================

CREATE TABLE checkin_records (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  event_id        UUID NOT NULL REFERENCES events(event_id) ON DELETE RESTRICT,
  checkin_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  points_awarded  INTEGER NOT NULL DEFAULT 0,
  sponsor_rank    VARCHAR(10) CHECK (sponsor_rank IN ('gold', 'silver', 'bronze')),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  -- 同一ユーザー/イベント/日の重複チェックイン防止
  UNIQUE (user_id, event_id, (checkin_at::date))
);

CREATE TRIGGER set_checkin_records_updated_at
  BEFORE UPDATE ON checkin_records
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

CREATE INDEX idx_checkin_records_user_id ON checkin_records (user_id);
CREATE INDEX idx_checkin_records_event_id ON checkin_records (event_id);

-- ============================================================================
-- 9. point_balances テーブル
-- ============================================================================

CREATE TABLE point_balances (
  user_id     UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE RESTRICT,
  balance     BIGINT NOT NULL DEFAULT 0 CHECK (balance >= 0 AND balance <= 999999999),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_point_balances_updated_at
  BEFORE UPDATE ON point_balances
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 10. point_transactions テーブル
-- ============================================================================

CREATE TABLE point_transactions (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  amount              BIGINT NOT NULL,
  reason              VARCHAR(200) NOT NULL,
  transaction_type    VARCHAR(20) NOT NULL CHECK (transaction_type IN ('earn', 'deduct', 'exchange')),
  related_entity_id   UUID,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_point_transactions_user_id ON point_transactions (user_id);
CREATE INDEX idx_point_transactions_created_at ON point_transactions (created_at);

-- ============================================================================
-- 11. spot_posts テーブル
-- ============================================================================

CREATE TABLE spot_posts (
  post_id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id           UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  nickname          VARCHAR(50) NOT NULL,
  spot_id           UUID NOT NULL,
  event_id          UUID NOT NULL REFERENCES events(event_id) ON DELETE RESTRICT,
  spot_name         VARCHAR(200) NOT NULL,
  text              VARCHAR(100) NOT NULL,
  image_url         VARCHAR(500),
  want_to_go_count  INTEGER NOT NULL DEFAULT 0 CHECK (want_to_go_count >= 0),
  region_id         VARCHAR(50) NOT NULL,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_spot_posts_updated_at
  BEFORE UPDATE ON spot_posts
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

CREATE INDEX idx_spot_posts_user_id ON spot_posts (user_id);
CREATE INDEX idx_spot_posts_region_id ON spot_posts (region_id);

-- ============================================================================
-- 12. polls テーブル（Groups CASCADE）
-- ============================================================================

CREATE TABLE polls (
  poll_id     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id    UUID NOT NULL REFERENCES groups(group_id) ON DELETE CASCADE,
  creator_id  UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  question    VARCHAR(500) NOT NULL,
  deadline    TIMESTAMPTZ NOT NULL,
  status      VARCHAR(20) NOT NULL DEFAULT 'active'
              CHECK (status IN ('active', 'closed')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_polls_updated_at
  BEFORE UPDATE ON polls
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 13. poll_options テーブル
-- ============================================================================

CREATE TABLE poll_options (
  option_id   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  poll_id     UUID NOT NULL REFERENCES polls(poll_id) ON DELETE CASCADE,
  event_id    UUID REFERENCES events(event_id) ON DELETE SET NULL,
  text        VARCHAR(200) NOT NULL,
  vote_count  INTEGER NOT NULL DEFAULT 0 CHECK (vote_count >= 0),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_poll_options_updated_at
  BEFORE UPDATE ON poll_options
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 14. poll_votes テーブル（投票者追跡）
-- ============================================================================

CREATE TABLE poll_votes (
  poll_id     UUID NOT NULL REFERENCES polls(poll_id) ON DELETE CASCADE,
  option_id   UUID NOT NULL REFERENCES poll_options(option_id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (poll_id, user_id)
);

-- ============================================================================
-- 15. chat_messages テーブル（Groups CASCADE）
-- ============================================================================

CREATE TABLE chat_messages (
  message_id  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id    UUID NOT NULL REFERENCES groups(group_id) ON DELETE CASCADE,
  sender_id   UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  content     VARCHAR(2000) NOT NULL CHECK (char_length(content) >= 1),
  timestamp   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_chat_messages_updated_at
  BEFORE UPDATE ON chat_messages
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

CREATE INDEX idx_chat_messages_group_id ON chat_messages (group_id, timestamp);

-- ============================================================================
-- 16. shared_items テーブル（Groups CASCADE）
-- ============================================================================

CREATE TABLE shared_items (
  item_id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shared_by_user_id   UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  target_group_id     UUID NOT NULL REFERENCES groups(group_id) ON DELETE CASCADE,
  event_id            UUID NOT NULL REFERENCES events(event_id) ON DELETE RESTRICT,
  shared_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_surprise_hidden  BOOLEAN NOT NULL DEFAULT FALSE,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_shared_items_updated_at
  BEFORE UPDATE ON shared_items
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 17. notification_settings テーブル
-- ============================================================================

CREATE TABLE notification_settings (
  user_id     UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
  frequency   VARCHAR(20) NOT NULL DEFAULT 'weekly'
              CHECK (frequency IN ('weekly', 'biweekly', 'monthly')),
  day_of_week INTEGER NOT NULL DEFAULT 5
              CHECK (day_of_week >= 1 AND day_of_week <= 7),
  time_slot   VARCHAR(20) NOT NULL DEFAULT 'evening'
              CHECK (time_slot IN ('morning', 'afternoon', 'evening')),
  device_token VARCHAR(500),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_notification_settings_updated_at
  BEFORE UPDATE ON notification_settings
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 18. point_exchange_rules テーブル
-- ============================================================================

CREATE TABLE point_exchange_rules (
  exchange_id      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name             VARCHAR(200) NOT NULL,
  required_points  INTEGER NOT NULL CHECK (required_points > 0),
  category         VARCHAR(50) NOT NULL
                   CHECK (category IN ('transport', 'spot_discount', 'premium_ai')),
  is_active        BOOLEAN NOT NULL DEFAULT TRUE,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_point_exchange_rules_updated_at
  BEFORE UPDATE ON point_exchange_rules
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 19. transport_tickets テーブル
-- ============================================================================

CREATE TABLE transport_tickets (
  ticket_id      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  name           VARCHAR(200) NOT NULL,
  points_cost    INTEGER NOT NULL CHECK (points_cost > 0),
  validity_type  VARCHAR(20) NOT NULL CHECK (validity_type IN ('day', 'trip')),
  region_id      VARCHAR(50) NOT NULL,
  is_used        BOOLEAN NOT NULL DEFAULT FALSE,
  valid_from     TIMESTAMPTZ,
  valid_until    TIMESTAMPTZ,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_transport_tickets_updated_at
  BEFORE UPDATE ON transport_tickets
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

CREATE INDEX idx_transport_tickets_user_id ON transport_tickets (user_id);

-- ============================================================================
-- 20. staff_codes テーブル
-- ============================================================================

CREATE TABLE staff_codes (
  code        VARCHAR(50) PRIMARY KEY,
  event_id    UUID NOT NULL REFERENCES events(event_id) ON DELETE CASCADE,
  event_title VARCHAR(200) NOT NULL,
  role        VARCHAR(20) NOT NULL CHECK (role IN ('stakeholder', 'organizer')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_staff_codes_updated_at
  BEFORE UPDATE ON staff_codes
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 21. work_experience_listings テーブル
-- ============================================================================

CREATE TABLE work_experience_listings (
  listing_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id      UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  title            VARCHAR(200) NOT NULL,
  description      TEXT NOT NULL,
  target_grades    VARCHAR(50)[] NOT NULL DEFAULT '{}',
  max_participants INTEGER NOT NULL CHECK (max_participants > 0),
  available_dates  TIMESTAMPTZ[] NOT NULL DEFAULT '{}',
  listing_start    TIMESTAMPTZ NOT NULL,
  listing_end      TIMESTAMPTZ NOT NULL,
  status           VARCHAR(20) NOT NULL DEFAULT 'pending'
                   CHECK (status IN ('pending', 'approved', 'rejected', 'expired')),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_work_experience_listings_updated_at
  BEFORE UPDATE ON work_experience_listings
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 22. work_experience_applications テーブル
-- ============================================================================

CREATE TABLE work_experience_applications (
  application_id  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  listing_id      UUID NOT NULL REFERENCES work_experience_listings(listing_id) ON DELETE RESTRICT,
  school_id       UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  preferred_date  TIMESTAMPTZ NOT NULL,
  num_students    INTEGER NOT NULL CHECK (num_students > 0),
  teacher_name    VARCHAR(100) NOT NULL,
  status          VARCHAR(20) NOT NULL DEFAULT 'applied'
                  CHECK (status IN ('applied', 'accepted', 'declined', 'completed')),
  applied_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at     TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_work_experience_applications_updated_at
  BEFORE UPDATE ON work_experience_applications
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 23. work_experience_feedback テーブル
-- ============================================================================

CREATE TABLE work_experience_feedback (
  feedback_id     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id  UUID NOT NULL REFERENCES work_experience_applications(application_id) ON DELETE RESTRICT,
  rating          INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment         TEXT,
  submitted_by    UUID NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
  submitted_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER set_work_experience_feedback_updated_at
  BEFORE UPDATE ON work_experience_feedback
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- ============================================================================
-- 24. user_want_to_go テーブル（新規）
-- ============================================================================

CREATE TABLE user_want_to_go (
  user_id     UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  post_id     UUID NOT NULL REFERENCES spot_posts(post_id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, post_id)
);

CREATE INDEX idx_user_want_to_go_post_id ON user_want_to_go (post_id);

-- ============================================================================
-- 25. user_follows テーブル（新規）
-- ============================================================================

CREATE TABLE user_follows (
  follower_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  followee_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (follower_id, followee_id),
  CHECK (follower_id != followee_id)
);

CREATE INDEX idx_user_follows_follower_id ON user_follows (follower_id);
CREATE INDEX idx_user_follows_followee_id ON user_follows (followee_id);

-- ============================================================================
-- 26. user_localens_stats テーブル（新規）
-- ============================================================================

CREATE TABLE user_localens_stats (
  user_id                    UUID PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE,
  post_count                 INTEGER NOT NULL DEFAULT 0 CHECK (post_count >= 0),
  total_want_to_go_received  INTEGER NOT NULL DEFAULT 0 CHECK (total_want_to_go_received >= 0),
  follower_count             INTEGER NOT NULL DEFAULT 0 CHECK (follower_count >= 0),
  following_count            INTEGER NOT NULL DEFAULT 0 CHECK (following_count >= 0),
  last_updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================================
-- トリガー関数: want_to_go_count 自動更新
-- user_want_to_go INSERT時にspot_posts.want_to_go_countを+1
-- user_want_to_go DELETE時にspot_posts.want_to_go_countを-1
-- ============================================================================

CREATE OR REPLACE FUNCTION trigger_update_want_to_go_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- spot_posts.want_to_go_count をインクリメント
    UPDATE spot_posts
    SET want_to_go_count = want_to_go_count + 1
    WHERE post_id = NEW.post_id;

    -- user_localens_stats.total_want_to_go_received をインクリメント
    UPDATE user_localens_stats
    SET total_want_to_go_received = total_want_to_go_received + 1,
        last_updated_at = NOW()
    WHERE user_id = (SELECT user_id FROM spot_posts WHERE post_id = NEW.post_id);

    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    -- spot_posts.want_to_go_count をデクリメント
    UPDATE spot_posts
    SET want_to_go_count = want_to_go_count - 1
    WHERE post_id = OLD.post_id;

    -- user_localens_stats.total_want_to_go_received をデクリメント
    UPDATE user_localens_stats
    SET total_want_to_go_received = total_want_to_go_received - 1,
        last_updated_at = NOW()
    WHERE user_id = (SELECT user_id FROM spot_posts WHERE post_id = OLD.post_id);

    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_want_to_go_count
  AFTER INSERT OR DELETE ON user_want_to_go
  FOR EACH ROW EXECUTE FUNCTION trigger_update_want_to_go_count();

-- ============================================================================
-- トリガー関数: follower/following 数 自動更新
-- user_follows INSERT時にfollower_count/following_countを+1
-- user_follows DELETE時にfollower_count/following_countを-1
-- ============================================================================

CREATE OR REPLACE FUNCTION trigger_update_follow_counts()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- フォロイーのfollower_countをインクリメント
    INSERT INTO user_localens_stats (user_id, follower_count, following_count, post_count, total_want_to_go_received, last_updated_at)
    VALUES (NEW.followee_id, 1, 0, 0, 0, NOW())
    ON CONFLICT (user_id) DO UPDATE
    SET follower_count = user_localens_stats.follower_count + 1,
        last_updated_at = NOW();

    -- フォロワーのfollowing_countをインクリメント
    INSERT INTO user_localens_stats (user_id, follower_count, following_count, post_count, total_want_to_go_received, last_updated_at)
    VALUES (NEW.follower_id, 0, 1, 0, 0, NOW())
    ON CONFLICT (user_id) DO UPDATE
    SET following_count = user_localens_stats.following_count + 1,
        last_updated_at = NOW();

    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    -- フォロイーのfollower_countをデクリメント
    UPDATE user_localens_stats
    SET follower_count = follower_count - 1,
        last_updated_at = NOW()
    WHERE user_id = OLD.followee_id;

    -- フォロワーのfollowing_countをデクリメント
    UPDATE user_localens_stats
    SET following_count = following_count - 1,
        last_updated_at = NOW()
    WHERE user_id = OLD.follower_id;

    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_follows_count
  AFTER INSERT OR DELETE ON user_follows
  FOR EACH ROW EXECUTE FUNCTION trigger_update_follow_counts();

-- ============================================================================
-- トリガー関数: post_count 自動更新
-- spot_posts INSERT時にuser_localens_stats.post_countを+1
-- spot_posts DELETE時にuser_localens_stats.post_countを-1
-- ============================================================================

CREATE OR REPLACE FUNCTION trigger_update_post_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO user_localens_stats (user_id, post_count, follower_count, following_count, total_want_to_go_received, last_updated_at)
    VALUES (NEW.user_id, 1, 0, 0, 0, NOW())
    ON CONFLICT (user_id) DO UPDATE
    SET post_count = user_localens_stats.post_count + 1,
        last_updated_at = NOW();
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE user_localens_stats
    SET post_count = post_count - 1,
        last_updated_at = NOW()
    WHERE user_id = OLD.user_id;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_spot_posts_count
  AFTER INSERT OR DELETE ON spot_posts
  FOR EACH ROW EXECUTE FUNCTION trigger_update_post_count();

COMMIT;

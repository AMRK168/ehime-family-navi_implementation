-- ============================================================
-- Migration 009: 審査員用ユーザー登録
-- Cognito sub: f704ca98-e0d1-701b-f808-f2076677699a
-- ============================================================

INSERT INTO users (user_id, display_name, email, account_type, auth_level, tenant_id, account_mode)
VALUES (
  'f704ca98-e0d1-701b-f808-f2076677699a',
  '審査員',
  'reviewer@ehime-navi.dev',
  'staff',
  9,
  'tenant_ehime',
  'personal'
) ON CONFLICT (user_id) DO UPDATE SET
  auth_level = 9,
  account_type = 'staff',
  display_name = '審査員';

-- user_settings も作成（アプリ起動時にエラーにならないように）
INSERT INTO user_settings (user_id, nickname, region)
VALUES ('f704ca98-e0d1-701b-f808-f2076677699a', '審査員', '愛媛県')
ON CONFLICT (user_id) DO NOTHING;

-- ポイント残高初期化（デモ用に1000ポイント付与）
INSERT INTO point_balances (user_id, balance)
VALUES ('f704ca98-e0d1-701b-f808-f2076677699a', 1000)
ON CONFLICT (user_id) DO NOTHING;

SELECT '審査員ユーザー登録完了: reviewer@ehime-navi.dev (auth_level=9)' AS status;

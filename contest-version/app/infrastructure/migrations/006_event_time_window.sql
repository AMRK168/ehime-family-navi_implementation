-- ============================================================
-- Migration 006: イベント時間ウィンドウカラム追加
-- 実行日: 2026-07-06
-- 対象: RDS PostgreSQL (ehime-navi-db)
-- 目的: チェックイン5層防御 Layer 3（時間ウィンドウ検証）対応
-- ============================================================

-- イベントの開始・終了時刻（チェックイン許可時間帯）
ALTER TABLE events ADD COLUMN IF NOT EXISTS start_time TIMESTAMPTZ;
ALTER TABLE events ADD COLUMN IF NOT EXISTS end_time TIMESTAMPTZ;

COMMENT ON COLUMN events.start_time IS 'チェックイン許可開始時刻。NULLの場合は時間制限なし';
COMMENT ON COLUMN events.end_time IS 'チェックイン許可終了時刻。NULLの場合は時間制限なし';

-- インデックス（時間ウィンドウ検索用）
CREATE INDEX IF NOT EXISTS idx_events_time_window ON events(start_time, end_time);

SELECT 'Migration 006 complete: start_time/end_time added to events' AS status;

-- ============================================================
-- Migration 007: イベントソース管理カラム追加
-- 実行日: 2026-07-08
-- 対象: RDS PostgreSQL (ehime-navi-db)
-- 目的: イベントソース管理ページ対応（status, rejection_reason, reviewed_at追加）
-- 前提: event_sourcesテーブルは既に本番環境に存在する
-- ============================================================

-- 管理用カラムの追加（IF NOT EXISTSでべき等性を確保）
ALTER TABLE event_sources ADD COLUMN IF NOT EXISTS status VARCHAR(20) DEFAULT 'pending';
ALTER TABLE event_sources ADD COLUMN IF NOT EXISTS rejection_reason TEXT;
ALTER TABLE event_sources ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;

-- CHECK制約: statusカラムの値を制限
-- 既存の制約がある場合はスキップ（DO NOTHINGパターン）
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_event_source_status'
      AND conrelid = 'event_sources'::regclass
  ) THEN
    ALTER TABLE event_sources
      ADD CONSTRAINT chk_event_source_status
      CHECK (status IN ('pending', 'active', 'rejected'));
  END IF;
END$$;

-- UNIQUE制約: url列の一意性を保証（重複URL登録防止）
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'event_sources_url_key'
      AND conrelid = 'event_sources'::regclass
  ) THEN
    ALTER TABLE event_sources
      ADD CONSTRAINT event_sources_url_key UNIQUE (url);
  END IF;
END$$;

-- updated_at自動更新トリガー（trigger_set_updated_at関数は001_initial_schemaで定義済み）
DROP TRIGGER IF EXISTS set_event_sources_updated_at ON event_sources;
CREATE TRIGGER set_event_sources_updated_at
  BEFORE UPDATE ON event_sources
  FOR EACH ROW EXECUTE FUNCTION trigger_set_updated_at();

-- 完了確認
SELECT 'Migration 007 complete: status, rejection_reason, reviewed_at added to event_sources' AS status;

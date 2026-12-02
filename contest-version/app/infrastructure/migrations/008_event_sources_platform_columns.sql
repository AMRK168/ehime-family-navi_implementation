-- Migration 008: イベントソース管理プラットフォーム拡張
-- tenant_idインデックス追加 + created_byカラム確保

ALTER TABLE event_sources ADD COLUMN IF NOT EXISTS tenant_id VARCHAR(100) NOT NULL DEFAULT 'tenant_ehime';
ALTER TABLE event_sources ADD COLUMN IF NOT EXISTS created_by VARCHAR(200);

CREATE INDEX IF NOT EXISTS idx_event_sources_tenant_id ON event_sources (tenant_id);

SELECT 'Migration 008 complete: tenant_id index + created_by column ensured' AS status;

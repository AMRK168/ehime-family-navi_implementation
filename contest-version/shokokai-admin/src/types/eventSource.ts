/**
 * イベントソース管理の型定義
 */

/** イベントソース */
export interface EventSource {
  source_id: string;
  url: string;
  name: string;
  source_type: 'html_link_list' | 'html_scrape';
  is_active: boolean;
  status: 'pending' | 'active' | 'rejected';
  last_scraped_at: string | null;
  last_status: string | null;
  error_message: string | null;
  rejection_reason: string | null;
  reviewed_at: string | null;
  created_at: string;
}

/** イベントソース追加/編集フォームデータ */
export interface EventSourceFormData {
  name: string;
  url: string;
  source_type: 'html_link_list' | 'html_scrape';
}

/** テストスクレイプ結果 */
export interface TestScrapeResult {
  totalCandidates: number;
  passedFilters: number;
  sampleEvents: string[];
}

/** AI判定結果 */
export interface ValidationResult {
  decision: 'APPROVED' | 'REJECTED';
  reason: string | null;
}

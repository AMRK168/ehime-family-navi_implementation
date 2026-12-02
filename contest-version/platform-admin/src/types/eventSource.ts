export interface EventSource {
  source_id: string;
  tenant_id: string;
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
  created_by: string | null;
  created_at: string;
}

export interface EventSourceFormData {
  tenant_id: string;
  name: string;
  url: string;
  source_type: 'html_link_list' | 'html_scrape';
}

export interface TestScrapeResult {
  totalCandidates: number;
  passedFilters: number;
  sampleEvents: string[];
}

export interface ValidationResult {
  decision: 'APPROVED' | 'REJECTED';
  reason: string | null;
}

export interface BulkToggleResult {
  updated: number;
  skipped: number;
  skippedReasons: string[];
}

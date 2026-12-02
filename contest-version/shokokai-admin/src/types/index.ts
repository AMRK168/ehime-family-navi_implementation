export * from './eventSource';

/**
 * 事業者アカウントの型定義
 * ※ユーザー個人情報は一切含まない。事業者情報のみ。
 */
export interface Business {
  id: string;
  name: string;
  tier: 'tier1' | 'tier2' | 'tier3' | 'tier4';
  area: string;
  address: string;
  status: 'active' | 'suspended' | 'pending';
  registeredAt: string;
  instagramLinked: boolean;
  lastSyncAt: string | null;
  childFriendlyFeatures: string[];
}

/** 事業者申請（審査用） */
export interface BusinessApplication {
  id: string;
  applicantName: string;
  businessType: string;
  requestedTier: 'tier1' | 'tier2' | 'tier3' | 'tier4';
  description: string;
  appliedAt: string;
  status: 'pending' | 'approved' | 'rejected';
}

/** 投稿モデレーション対象 */
export interface FlaggedPost {
  id: string;
  postContent: string;
  spotName: string;
  flagReason: string;
  flaggedAt: string;
  aiConfidence: number;
  status: 'pending' | 'approved' | 'deleted';
}

/** KPIデータ */
export interface KpiData {
  date: string;
  mau: number;
  dau: number;
  checkins: number;
  newUsers: number;
  activeBusinesses: number;
  posts: number;
}

/**
 * ユーザーサポート用 — 最小限の情報のみ
 * ※名前・住所・行動履歴などの個人情報は一切含まない
 * ポイント残高の「数値」のみ確認可能。利用履歴の詳細は見えない。
 */
export interface UserSupportInfo {
  userId: string;       // 内部ID（匿名化済み）
  nickname: string;     // ユーザーが自ら設定した表示名
  pointBalance: number; // ポイント残高（数値のみ）
  accountStatus: 'active' | 'suspended' | 'deleted';
  registeredAt: string;
}

/** お知らせ記事 */
export interface Announcement {
  announcement_id: string;
  title: string;
  body: string;
  category: 'general' | 'event' | 'maintenance' | 'urgent';
  is_published: boolean;
  published_at: string | null;
  expires_at: string | null;
  created_by: string | null;
  created_at: string;
  updated_at: string;
}

/** 事業者申請（API用・詳細版） */
export interface BusinessApplicationData {
  application_id: string;
  business_name: string;
  representative_name: string;
  phone: string | null;
  email: string | null;
  address: string | null;
  business_type: string | null;
  requested_tier: string;
  description: string | null;
  status: 'pending' | 'approved' | 'rejected';
  reviewed_by: string | null;
  reviewed_at: string | null;
  rejection_reason: string | null;
  created_at: string;
}

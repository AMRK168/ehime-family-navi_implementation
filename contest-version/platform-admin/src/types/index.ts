/** フィーチャーフラグ */
export interface FeatureFlag {
  key: string;
  label: string;
  enabled: boolean;
  updatedAt: string;
  updatedBy: string;
}

/** ティア定義 */
export interface TierDefinition {
  tier: string;
  label: string;
  criteria: string;
  enabledFeatures: string[];
  businessCount: number;
}

/** ティア昇格リクエスト */
export interface TierUpgradeRequest {
  id: string;
  businessName: string;
  currentTier: string;
  requestedTier: string;
  reason: string;
  requestedAt: string;
  status: 'pending' | 'approved' | 'rejected';
}

/** 事業者スコア */
export interface BusinessScore {
  businessId: string;
  businessName: string;
  tier: string;
  overallScore: number;
  checkinScore: number;
  reviewScore: number;
  engagementScore: number;
  updatedAt: string;
}

/** テナント（エリア） */
export interface Tenant {
  id: string;
  name: string;
  region: string;
  status: 'active' | 'onboarding' | 'inactive';
  mau: number;
  businesses: number;
  launchedAt: string;
  monthlyBudgetUsd: number;    // 月額予算上限（USD）
  currentCostUsd: number;      // 当月のコスト実績（USD）
}

/** コストアラート */
export interface CostAlert {
  id: string;
  tenantId: string;
  level: 'info' | 'warning' | 'critical' | 'emergency';
  threshold: number;           // 閾値（%）
  currentUsage: number;        // 現在の使用率（%）
  message: string;
  triggeredAt: string;
  acknowledged: boolean;
}

/** 監査ログ（テナント越境検知含む） */
export interface AuditLog {
  id: string;
  tenantId: string;
  userId: string;
  action: string;
  target: string;
  result: 'success' | 'denied' | 'error';
  reason?: string;
  timestamp: string;
  ipAddress: string;
}

/** 商品券プリセット */
export interface VoucherPreset {
  presetId: string;
  tenantId: string;        // どのエリア用の額面設定か（全国展開時に必須）
  amount: number;
  premiumRate: number;
  displayName: string;
  isActive: boolean;
  decisionRef: string;
  updatedAt: string;
}

/** 商品券発行ルール */
export interface VoucherRules {
  ruleId: string;
  tenantId: string;        // どのエリア用の発行制限か（全国展開時に必須）
  maxPerOperation: number;
  maxPerDay: number;
  maxPerMonth: number;
  validityDays: number;
  autoApproveTimeoutHours: number;
}

/** 仕様変更リクエスト */
export interface ChangeRequest {
  id: string;
  requester: string;
  title: string;
  description: string;
  priority: 'low' | 'medium' | 'high';
  requestedAt: string;
  status: 'pending' | 'approved' | 'rejected';
}

/** 収益データ */
export interface RevenueData {
  month: string;
  licenseFee: number;
  revenueShare: number;
  awsCost: number;
  profit: number;
}

/** AIモデレーション精度 */
export interface ModerationMetrics {
  week: string;
  totalReviewed: number;
  truePositive: number;
  falsePositive: number;
  falseNegative: number;
  precision: number;
  recall: number;
}

/** KPI概要データ */
export interface KpiSummary {
  mau: number;
  checkinCount: number;
  postCount: number;
  userCount: number;
}

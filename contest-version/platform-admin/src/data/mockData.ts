import type {
  FeatureFlag, TierDefinition, TierUpgradeRequest, BusinessScore,
  Tenant, VoucherPreset, VoucherRules, ChangeRequest, RevenueData, ModerationMetrics,
} from '../types';

export const mockFeatureFlags: FeatureFlag[] = [
  { key: 'enableSearchRedesign', label: '検索画面改修', enabled: true, updatedAt: '2026-06-20', updatedBy: '植田' },
  { key: 'enableAiRecommendation', label: 'AIおすすめ通知', enabled: true, updatedAt: '2026-06-18', updatedBy: '植田' },
  { key: 'enableMapSearch', label: '地図検索', enabled: true, updatedAt: '2026-06-15', updatedBy: '植田' },
  { key: 'enableNotification', label: '通知機能', enabled: false, updatedAt: '2026-06-10', updatedBy: '植田' },
  { key: 'enablePointExchange', label: 'ポイント交換', enabled: false, updatedAt: '2026-06-10', updatedBy: '植田' },
  { key: 'enableLocaLens', label: 'LocaLens（SNS）', enabled: true, updatedAt: '2026-06-22', updatedBy: '植田' },
  { key: 'enableWorkExperience', label: '職場体験マッチング', enabled: false, updatedAt: '2026-06-01', updatedBy: '植田' },
];

export const mockTierDefinitions: TierDefinition[] = [
  { tier: 'tier1', label: '個人・小規模', criteria: '従業員5名以下・法人格不要', enabledFeatures: ['基本掲載', '投稿', 'Instagram連携'], businessCount: 280 },
  { tier: 'tier2', label: '法人', criteria: '従業員6名以上・商工会会員', enabledFeatures: ['基本掲載', '投稿', 'Instagram連携', '有料ブースト', '分析ダッシュボード'], businessCount: 150 },
  { tier: 'tier3', label: 'スポンサー', criteria: '従業員50名以上・CSR/ESG予算あり', enabledFeatures: ['専用スポンサー枠', '広告管理', '全機能'], businessCount: 30 },
  { tier: 'tier4', label: '教育機関', criteria: '学校法人・教育連携意志あり', enabledFeatures: ['職場体験検索', '申込管理', 'フィードバック'], businessCount: 20 },
];

export const mockTierRequests: TierUpgradeRequest[] = [
  { id: 'req_001', businessName: '道後カフェ まどんな', currentTier: 'tier1', requestedTier: 'tier2', reason: '法人化完了。従業員8名に増加。', requestedAt: '2026-06-24', status: 'pending' },
  { id: 'req_002', businessName: '伊予銀行', currentTier: 'tier2', requestedTier: 'tier3', reason: '地域支援CSR枠でスポンサー参加希望', requestedAt: '2026-06-25', status: 'pending' },
];

export const mockBusinessScores: BusinessScore[] = [
  { businessId: 'biz_001', businessName: '道後カフェ まどんな', tier: 'tier1', overallScore: 82, checkinScore: 90, reviewScore: 78, engagementScore: 75, updatedAt: '2026-06-26' },
  { businessId: 'biz_003', businessName: '伊予鉄グループ', tier: 'tier3', overallScore: 91, checkinScore: 95, reviewScore: 88, engagementScore: 90, updatedAt: '2026-06-26' },
  { businessId: 'biz_002', businessName: 'みかん農園 はまだ', tier: 'tier1', overallScore: 68, checkinScore: 55, reviewScore: 80, engagementScore: 70, updatedAt: '2026-06-26' },
  { businessId: 'biz_004', businessName: '今治タオル工房 織姫', tier: 'tier2', overallScore: 74, checkinScore: 70, reviewScore: 82, engagementScore: 68, updatedAt: '2026-06-26' },
];

export const mockTenants: Tenant[] = [
  { id: 'tenant_ehime', name: '愛媛県', region: '四国', status: 'active', mau: 5000, businesses: 480, launchedAt: '2026-04-01', monthlyBudgetUsd: 50, currentCostUsd: 38 },
  { id: 'tenant_kagawa', name: '香川県', region: '四国', status: 'onboarding', mau: 0, businesses: 0, launchedAt: '', monthlyBudgetUsd: 50, currentCostUsd: 0 },
  { id: 'tenant_tokushima', name: '徳島県', region: '四国', status: 'inactive', mau: 0, businesses: 0, launchedAt: '', monthlyBudgetUsd: 50, currentCostUsd: 0 },
];

export const mockVoucherPresets: VoucherPreset[] = [
  { presetId: 'vp_001', tenantId: 'tenant_ehime', amount: 500, premiumRate: 0.2, displayName: '500円券（600円分）', isActive: true, decisionRef: '2026-05-15 三者協議', updatedAt: '2026-05-15' },
  { presetId: 'vp_002', tenantId: 'tenant_ehime', amount: 1000, premiumRate: 0.2, displayName: '1,000円券（1,200円分）', isActive: true, decisionRef: '2026-05-15 三者協議', updatedAt: '2026-05-15' },
  { presetId: 'vp_003', tenantId: 'tenant_ehime', amount: 3000, premiumRate: 0.1, displayName: '3,000円券（3,300円分）', isActive: true, decisionRef: '2026-05-15 三者協議', updatedAt: '2026-05-15' },
  { presetId: 'vp_004', tenantId: 'tenant_ehime', amount: 5000, premiumRate: 0.1, displayName: '5,000円券（5,500円分）', isActive: false, decisionRef: '2026-05-15 三者協議', updatedAt: '2026-06-01' },
];

export const mockVoucherRules: VoucherRules = {
  ruleId: 'rule_ehime_001',
  tenantId: 'tenant_ehime',
  maxPerOperation: 100,
  maxPerDay: 500,
  maxPerMonth: 5000,
  validityDays: 180,
  autoApproveTimeoutHours: 24,
};

export const mockChangeRequests: ChangeRequest[] = [
  { id: 'cr_001', requester: '商工会 田中', title: 'ポイント還元率の変更', description: 'チェックインポイントを10pt→15ptに引き上げたい', priority: 'medium', requestedAt: '2026-06-23', status: 'pending' },
  { id: 'cr_002', requester: 'SIer 山田', title: 'API レスポンス形式の変更', description: 'イベント一覧APIのページネーションパラメータを変更したい', priority: 'low', requestedAt: '2026-06-24', status: 'pending' },
];

export const mockRevenueData: RevenueData[] = [
  { month: '2026-01', licenseFee: 150000, revenueShare: 20000, awsCost: 30000, profit: 140000 },
  { month: '2026-02', licenseFee: 150000, revenueShare: 35000, awsCost: 32000, profit: 153000 },
  { month: '2026-03', licenseFee: 150000, revenueShare: 48000, awsCost: 33000, profit: 165000 },
  { month: '2026-04', licenseFee: 150000, revenueShare: 62000, awsCost: 35000, profit: 177000 },
  { month: '2026-05', licenseFee: 150000, revenueShare: 78000, awsCost: 36000, profit: 192000 },
  { month: '2026-06', licenseFee: 150000, revenueShare: 95000, awsCost: 38000, profit: 207000 },
];

export const mockModerationMetrics: ModerationMetrics[] = [
  { week: 'W22', totalReviewed: 120, truePositive: 8, falsePositive: 3, falseNegative: 1, precision: 0.73, recall: 0.89 },
  { week: 'W23', totalReviewed: 145, truePositive: 10, falsePositive: 2, falseNegative: 0, precision: 0.83, recall: 1.0 },
  { week: 'W24', totalReviewed: 160, truePositive: 12, falsePositive: 1, falseNegative: 1, precision: 0.92, recall: 0.92 },
  { week: 'W25', totalReviewed: 180, truePositive: 9, falsePositive: 2, falseNegative: 0, precision: 0.82, recall: 1.0 },
];


import type { CostAlert, AuditLog } from '../types';

export const mockCostAlerts: CostAlert[] = [
  { id: 'ca_001', tenantId: 'tenant_ehime', level: 'warning', threshold: 80, currentUsage: 76, message: '月額予算の76%に到達。現在$38/$50。', triggeredAt: '2026-06-25T10:00:00', acknowledged: false },
];

export const mockAuditLogs: AuditLog[] = [
  { id: 'al_001', tenantId: 'tenant_ehime', userId: 'staff_tanaka', action: 'voucher_issue', target: 'vp_001 x 50枚', result: 'success', timestamp: '2026-06-25T14:30:00', ipAddress: '192.168.1.10' },
  { id: 'al_002', tenantId: 'tenant_ehime', userId: 'staff_tanaka', action: 'business_edit', target: 'biz_001 営業時間変更', result: 'success', timestamp: '2026-06-25T15:00:00', ipAddress: '192.168.1.10' },
  { id: 'al_003', tenantId: 'tenant_kagawa', userId: 'staff_tanaka', action: 'voucher_issue', target: 'vp_002 x 10枚', result: 'denied', reason: 'TENANT_MISMATCH: 愛媛県職員が香川県データへアクセス試行', timestamp: '2026-06-25T15:05:00', ipAddress: '192.168.1.10' },
  { id: 'al_004', tenantId: 'tenant_ehime', userId: 'unknown', action: 'api_access', target: '/api/businesses', result: 'denied', reason: 'RATE_LIMIT_EXCEEDED: 1IPから秒間50リクエスト検知', timestamp: '2026-06-25T16:20:00', ipAddress: '203.0.113.42' },
];

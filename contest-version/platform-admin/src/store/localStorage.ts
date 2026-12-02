/**
 * localStorage ベースのデータストア（プラットフォーム管理用）
 */

import {
  mockFeatureFlags, mockTierDefinitions, mockTierRequests,
  mockBusinessScores, mockTenants, mockVoucherPresets, mockVoucherRules,
  mockChangeRequests, mockRevenueData, mockModerationMetrics,
  mockCostAlerts, mockAuditLogs,
} from '../data/mockData';
import type {
  FeatureFlag, TierDefinition, TierUpgradeRequest, BusinessScore,
  Tenant, VoucherPreset, VoucherRules, ChangeRequest, RevenueData,
  ModerationMetrics, CostAlert, AuditLog,
} from '../types';

const KEYS = {
  featureFlags: 'platform_feature_flags',
  tierDefinitions: 'platform_tier_definitions',
  tierRequests: 'platform_tier_requests',
  businessScores: 'platform_business_scores',
  tenants: 'platform_tenants',
  voucherPresets: 'platform_voucher_presets',
  voucherRules: 'platform_voucher_rules',
  changeRequests: 'platform_change_requests',
  revenueData: 'platform_revenue_data',
  moderationMetrics: 'platform_moderation_metrics',
  costAlerts: 'platform_cost_alerts',
  auditLogs: 'platform_audit_logs',
  initialized: 'platform_initialized',
} as const;

export function initializeStore(): void {
  if (localStorage.getItem(KEYS.initialized)) return;
  localStorage.setItem(KEYS.featureFlags, JSON.stringify(mockFeatureFlags));
  localStorage.setItem(KEYS.tierDefinitions, JSON.stringify(mockTierDefinitions));
  localStorage.setItem(KEYS.tierRequests, JSON.stringify(mockTierRequests));
  localStorage.setItem(KEYS.businessScores, JSON.stringify(mockBusinessScores));
  localStorage.setItem(KEYS.tenants, JSON.stringify(mockTenants));
  localStorage.setItem(KEYS.voucherPresets, JSON.stringify(mockVoucherPresets));
  localStorage.setItem(KEYS.voucherRules, JSON.stringify(mockVoucherRules));
  localStorage.setItem(KEYS.changeRequests, JSON.stringify(mockChangeRequests));
  localStorage.setItem(KEYS.revenueData, JSON.stringify(mockRevenueData));
  localStorage.setItem(KEYS.moderationMetrics, JSON.stringify(mockModerationMetrics));
  localStorage.setItem(KEYS.costAlerts, JSON.stringify(mockCostAlerts));
  localStorage.setItem(KEYS.auditLogs, JSON.stringify(mockAuditLogs));
  localStorage.setItem(KEYS.initialized, 'true');
}

// ─── Feature Flags ───
export function getFeatureFlags(): FeatureFlag[] {
  return JSON.parse(localStorage.getItem(KEYS.featureFlags) || '[]');
}
export function toggleFeatureFlag(key: string): void {
  const flags = getFeatureFlags();
  const flag = flags.find((f) => f.key === key);
  if (flag) {
    flag.enabled = !flag.enabled;
    flag.updatedAt = new Date().toISOString().slice(0, 10);
    localStorage.setItem(KEYS.featureFlags, JSON.stringify(flags));
  }
}

// ─── Tier Requests ───
export function getTierRequests(): TierUpgradeRequest[] {
  return JSON.parse(localStorage.getItem(KEYS.tierRequests) || '[]');
}
export function updateTierRequest(id: string, status: 'approved' | 'rejected'): void {
  const reqs = getTierRequests();
  const req = reqs.find((r) => r.id === id);
  if (req) {
    req.status = status;
    localStorage.setItem(KEYS.tierRequests, JSON.stringify(reqs));
  }
}

// ─── Tier Definitions ───
export function getTierDefinitions(): TierDefinition[] {
  return JSON.parse(localStorage.getItem(KEYS.tierDefinitions) || '[]');
}

// ─── Business Scores ───
export function getBusinessScores(): BusinessScore[] {
  return JSON.parse(localStorage.getItem(KEYS.businessScores) || '[]');
}

// ─── Tenants ───
export function getTenants(): Tenant[] {
  return JSON.parse(localStorage.getItem(KEYS.tenants) || '[]');
}
export function addTenant(tenant: Tenant): void {
  const list = getTenants();
  list.push(tenant);
  localStorage.setItem(KEYS.tenants, JSON.stringify(list));
}

// ─── Voucher Presets ───
export function getVoucherPresets(): VoucherPreset[] {
  return JSON.parse(localStorage.getItem(KEYS.voucherPresets) || '[]');
}
export function toggleVoucherPreset(presetId: string): void {
  const list = getVoucherPresets();
  const preset = list.find((p) => p.presetId === presetId);
  if (preset) {
    preset.isActive = !preset.isActive;
    preset.updatedAt = new Date().toISOString().slice(0, 10);
    localStorage.setItem(KEYS.voucherPresets, JSON.stringify(list));
  }
}

// ─── Voucher Rules ───
export function getVoucherRules(): VoucherRules {
  return JSON.parse(localStorage.getItem(KEYS.voucherRules) || '{}');
}
export function saveVoucherRules(rules: VoucherRules): void {
  localStorage.setItem(KEYS.voucherRules, JSON.stringify(rules));
}

// ─── Change Requests ───
export function getChangeRequests(): ChangeRequest[] {
  return JSON.parse(localStorage.getItem(KEYS.changeRequests) || '[]');
}
export function updateChangeRequest(id: string, status: 'approved' | 'rejected'): void {
  const list = getChangeRequests();
  const req = list.find((r) => r.id === id);
  if (req) {
    req.status = status;
    localStorage.setItem(KEYS.changeRequests, JSON.stringify(list));
  }
}

// ─── Revenue ───
export function getRevenueData(): RevenueData[] {
  return JSON.parse(localStorage.getItem(KEYS.revenueData) || '[]');
}

// ─── Moderation Metrics ───
export function getModerationMetrics(): ModerationMetrics[] {
  return JSON.parse(localStorage.getItem(KEYS.moderationMetrics) || '[]');
}

// ─── Cost Alerts ───
export function getCostAlerts(): CostAlert[] {
  return JSON.parse(localStorage.getItem(KEYS.costAlerts) || '[]');
}
export function acknowledgeCostAlert(id: string): void {
  const list = getCostAlerts();
  const alert = list.find((a) => a.id === id);
  if (alert) {
    alert.acknowledged = true;
    localStorage.setItem(KEYS.costAlerts, JSON.stringify(list));
  }
}

// ─── Audit Logs ───
export function getAuditLogs(): AuditLog[] {
  return JSON.parse(localStorage.getItem(KEYS.auditLogs) || '[]');
}

// ─── Reset ───
export function resetStore(): void {
  Object.values(KEYS).forEach((key) => localStorage.removeItem(key));
  initializeStore();
}

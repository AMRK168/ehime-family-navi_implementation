/**
 * プラットフォーム管理システム用データソース抽象インターフェース
 *
 * 【設計意図】
 * - localStorage実装（デモ用）とAPI実装（本番ハイブリッド）を差し替え可能にする
 * - 全メソッドがPromiseを返すため、API呼び出し（非同期）にも対応
 *
 * 【ハイブリッド戦略】
 * RDSに専用テーブルがあるデータ（events, users等）→ API経由
 * RDSに未対応のデータ（featureFlags, tierDefinitions等）→ localStorage
 */

import type {
  FeatureFlag, TierDefinition, TierUpgradeRequest, BusinessScore,
  Tenant, VoucherPreset, VoucherRules, ChangeRequest, RevenueData,
  ModerationMetrics, CostAlert, AuditLog, KpiSummary,
} from '../types';

export interface IDataSource {
  // ─── Feature Flags ───
  getFeatureFlags(): Promise<FeatureFlag[]>;
  toggleFeatureFlag(key: string): Promise<void>;

  // ─── Tier Management ───
  getTierDefinitions(): Promise<TierDefinition[]>;
  getTierRequests(): Promise<TierUpgradeRequest[]>;
  updateTierRequest(id: string, status: 'approved' | 'rejected'): Promise<void>;

  // ─── Business Scores ───
  getBusinessScores(): Promise<BusinessScore[]>;

  // ─── Tenants ───
  getTenants(): Promise<Tenant[]>;
  addTenant(tenant: Tenant): Promise<void>;

  // ─── Voucher ───
  getVoucherPresets(): Promise<VoucherPreset[]>;
  toggleVoucherPreset(presetId: string): Promise<void>;
  getVoucherRules(): Promise<VoucherRules>;
  saveVoucherRules(rules: VoucherRules): Promise<void>;

  // ─── Change Requests ───
  getChangeRequests(): Promise<ChangeRequest[]>;
  updateChangeRequest(id: string, status: 'approved' | 'rejected'): Promise<void>;

  // ─── Revenue ───
  getRevenueData(): Promise<RevenueData[]>;

  // ─── Moderation ───
  getModerationMetrics(): Promise<ModerationMetrics[]>;

  // ─── Cost & Audit ───
  getCostAlerts(): Promise<CostAlert[]>;
  acknowledgeCostAlert(id: string): Promise<void>;
  getAuditLogs(): Promise<AuditLog[]>;

  // ─── KPI ───
  getKpiSummary(): Promise<KpiSummary>;

  // ─── Reset ───
  resetStore(): Promise<void>;
}

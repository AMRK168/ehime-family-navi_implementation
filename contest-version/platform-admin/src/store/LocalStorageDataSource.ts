/**
 * localStorage実装のデータソース（IDataSourceに準拠）
 * デモ・プレゼン用。本番ではApiDataSourceに差し替える。
 */

import type { IDataSource } from './IDataSource';
import type {
  FeatureFlag, TierDefinition, TierUpgradeRequest, BusinessScore,
  Tenant, VoucherPreset, VoucherRules, ChangeRequest, RevenueData,
  ModerationMetrics, CostAlert, AuditLog, KpiSummary,
} from '../types';
import * as store from './localStorage';

export class LocalStorageDataSource implements IDataSource {
  // ─── Feature Flags ───
  async getFeatureFlags(): Promise<FeatureFlag[]> {
    return store.getFeatureFlags();
  }
  async toggleFeatureFlag(key: string): Promise<void> {
    store.toggleFeatureFlag(key);
  }

  // ─── Tier Management ───
  async getTierDefinitions(): Promise<TierDefinition[]> {
    return store.getTierDefinitions();
  }
  async getTierRequests(): Promise<TierUpgradeRequest[]> {
    return store.getTierRequests();
  }
  async updateTierRequest(id: string, status: 'approved' | 'rejected'): Promise<void> {
    store.updateTierRequest(id, status);
  }

  // ─── Business Scores ───
  async getBusinessScores(): Promise<BusinessScore[]> {
    return store.getBusinessScores();
  }

  // ─── Tenants ───
  async getTenants(): Promise<Tenant[]> {
    return store.getTenants();
  }
  async addTenant(tenant: Tenant): Promise<void> {
    store.addTenant(tenant);
  }

  // ─── Voucher ───
  async getVoucherPresets(): Promise<VoucherPreset[]> {
    return store.getVoucherPresets();
  }
  async toggleVoucherPreset(presetId: string): Promise<void> {
    store.toggleVoucherPreset(presetId);
  }
  async getVoucherRules(): Promise<VoucherRules> {
    return store.getVoucherRules();
  }
  async saveVoucherRules(rules: VoucherRules): Promise<void> {
    store.saveVoucherRules(rules);
  }

  // ─── Change Requests ───
  async getChangeRequests(): Promise<ChangeRequest[]> {
    return store.getChangeRequests();
  }
  async updateChangeRequest(id: string, status: 'approved' | 'rejected'): Promise<void> {
    store.updateChangeRequest(id, status);
  }

  // ─── Revenue ───
  async getRevenueData(): Promise<RevenueData[]> {
    return store.getRevenueData();
  }

  // ─── Moderation ───
  async getModerationMetrics(): Promise<ModerationMetrics[]> {
    return store.getModerationMetrics();
  }

  // ─── Cost & Audit ───
  async getCostAlerts(): Promise<CostAlert[]> {
    return store.getCostAlerts();
  }
  async acknowledgeCostAlert(id: string): Promise<void> {
    store.acknowledgeCostAlert(id);
  }
  async getAuditLogs(): Promise<AuditLog[]> {
    return store.getAuditLogs();
  }

  // ─── Reset ───
  async resetStore(): Promise<void> {
    store.resetStore();
  }

  // ─── KPI ───
  async getKpiSummary(): Promise<KpiSummary> {
    return {
      mau: 1250,
      checkinCount: 8430,
      postCount: 3210,
      userCount: 4500,
    };
  }
}

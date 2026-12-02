/**
 * API実装のデータソース（IDataSourceに準拠）- ハイブリッド版
 *
 * 【ハイブリッド戦略】
 * RDSテーブルが存在するデータ → API Gateway + Lambda + RDS PostgreSQL
 *   - events, users, spot_posts, checkin_records, point_balances
 *   - feature-flags（現在はLambda側モック、将来DB化）
 *
 * RDSテーブルが未実装のデータ → 引き続きlocalStorage
 *   - featureFlags, tierDefinitions, voucherPresets, tenants等
 *
 * 認証は Cognito USER_PASSWORD_AUTH フローで IdToken を取得。
 */

import type { IDataSource } from './IDataSource';
import type {
  FeatureFlag, TierDefinition, TierUpgradeRequest, BusinessScore,
  Tenant, VoucherPreset, VoucherRules, ChangeRequest, RevenueData,
  ModerationMetrics, CostAlert, AuditLog, KpiSummary,
} from '../types';
import * as localStore from './localStorage';

const API_BASE_URL = import.meta.env.VITE_API_BASE_URL || '';
const COGNITO_REGION = import.meta.env.VITE_COGNITO_REGION || 'ap-northeast-1';
const COGNITO_CLIENT_ID = import.meta.env.VITE_COGNITO_CLIENT_ID || '';
const LOGIN_EMAIL = import.meta.env.VITE_LOGIN_EMAIL || '';
const LOGIN_PASSWORD = import.meta.env.VITE_LOGIN_PASSWORD || '';

export class ApiDataSource implements IDataSource {
  private idToken: string | null = null;
  private tokenExpiry: number = 0;

  // ─── 認証 ───

  private async getIdToken(): Promise<string> {
    if (this.idToken && Date.now() < this.tokenExpiry) {
      return this.idToken;
    }

    const cognitoUrl = `https://cognito-idp.${COGNITO_REGION}.amazonaws.com/`;

    const response = await fetch(cognitoUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-amz-json-1.1',
        'X-Amz-Target': 'AWSCognitoIdentityProviderService.InitiateAuth',
      },
      body: JSON.stringify({
        AuthFlow: 'USER_PASSWORD_AUTH',
        ClientId: COGNITO_CLIENT_ID,
        AuthParameters: {
          USERNAME: LOGIN_EMAIL,
          PASSWORD: LOGIN_PASSWORD,
        },
      }),
    });

    if (!response.ok) {
      const errBody = await response.text();
      throw new Error(`Cognito auth failed: ${response.status} ${errBody}`);
    }

    const data = await response.json();
    this.idToken = data.AuthenticationResult.IdToken;
    this.tokenExpiry = Date.now() + 50 * 60 * 1000;

    return this.idToken!;
  }

  private async apiGet<T>(path: string): Promise<T> {
    const token = await this.getIdToken();
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'GET',
      headers: {
        'Authorization': token,
        'Content-Type': 'application/json',
      },
    });

    if (!response.ok) {
      throw new Error(`API GET ${path} failed: ${response.status}`);
    }

    return response.json();
  }

  private async apiPut<T>(path: string, body?: unknown): Promise<T> {
    const token = await this.getIdToken();
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'PUT',
      headers: {
        'Authorization': token,
        'Content-Type': 'application/json',
      },
      body: body ? JSON.stringify(body) : undefined,
    });

    if (!response.ok) {
      throw new Error(`API PUT ${path} failed: ${response.status}`);
    }

    return response.json();
  }

  // ═══════════════════════════════════════════════════════════════
  // API経由（RDSテーブルあり）
  // ═══════════════════════════════════════════════════════════════

  // ─── Feature Flags（Lambda側モック → 将来DB化） ───
  async getFeatureFlags(): Promise<FeatureFlag[]> {
    try {
      const data = await this.apiGet<{ flags: FeatureFlag[] }>('/admin/feature-flags');
      return data.flags;
    } catch {
      // APIエラー時はlocalStorageフォールバック
      return localStore.getFeatureFlags();
    }
  }

  async toggleFeatureFlag(key: string): Promise<void> {
    try {
      await this.apiPut(`/admin/feature-flags/${key}/toggle`);
    } catch {
      console.warn('[ApiDataSource] toggleFeatureFlag: APIエラー、localStorageフォールバックを使用');
      localStore.toggleFeatureFlag(key);
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // localStorage経由（RDSテーブル未実装）
  // ═══════════════════════════════════════════════════════════════

  // ─── Tier Management ───
  async getTierDefinitions(): Promise<TierDefinition[]> {
    return localStore.getTierDefinitions();
  }
  async getTierRequests(): Promise<TierUpgradeRequest[]> {
    return localStore.getTierRequests();
  }
  async updateTierRequest(id: string, status: 'approved' | 'rejected'): Promise<void> {
    localStore.updateTierRequest(id, status);
  }

  // ─── Business Scores ───
  async getBusinessScores(): Promise<BusinessScore[]> {
    return localStore.getBusinessScores();
  }

  // ─── Tenants ───
  async getTenants(): Promise<Tenant[]> {
    return localStore.getTenants();
  }
  async addTenant(tenant: Tenant): Promise<void> {
    localStore.addTenant(tenant);
  }

  // ─── Voucher ───
  async getVoucherPresets(): Promise<VoucherPreset[]> {
    return localStore.getVoucherPresets();
  }
  async toggleVoucherPreset(presetId: string): Promise<void> {
    localStore.toggleVoucherPreset(presetId);
  }
  async getVoucherRules(): Promise<VoucherRules> {
    return localStore.getVoucherRules();
  }
  async saveVoucherRules(rules: VoucherRules): Promise<void> {
    localStore.saveVoucherRules(rules);
  }

  // ─── Change Requests ───
  async getChangeRequests(): Promise<ChangeRequest[]> {
    return localStore.getChangeRequests();
  }
  async updateChangeRequest(id: string, status: 'approved' | 'rejected'): Promise<void> {
    localStore.updateChangeRequest(id, status);
  }

  // ─── Revenue ───
  async getRevenueData(): Promise<RevenueData[]> {
    return localStore.getRevenueData();
  }

  // ─── Moderation ───
  async getModerationMetrics(): Promise<ModerationMetrics[]> {
    return localStore.getModerationMetrics();
  }

  // ─── Cost & Audit ───
  async getCostAlerts(): Promise<CostAlert[]> {
    return localStore.getCostAlerts();
  }
  async acknowledgeCostAlert(id: string): Promise<void> {
    localStore.acknowledgeCostAlert(id);
  }
  async getAuditLogs(): Promise<AuditLog[]> {
    return localStore.getAuditLogs();
  }

  // ─── Reset ───
  async resetStore(): Promise<void> {
    localStore.resetStore();
  }

  // ─── KPI ───
  async getKpiSummary(): Promise<KpiSummary> {
    const data = await this.apiGet<{
      kpiData: Array<{
        date: string;
        mau: number;
        dau: number;
        newUsers: number;
        checkins: number;
        activeBusinesses: number;
        posts: number;
        totalUsers: number;
      }>;
    }>('/admin/kpi');

    if (!data.kpiData || data.kpiData.length === 0) {
      return { mau: 0, checkinCount: 0, postCount: 0, userCount: 0 };
    }

    const latest = data.kpiData[data.kpiData.length - 1];
    return {
      mau: latest.mau,
      checkinCount: latest.checkins,
      postCount: latest.posts,
      userCount: latest.totalUsers,
    };
  }
}

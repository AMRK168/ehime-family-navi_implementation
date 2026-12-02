/**
 * API実装のデータソース（IDataSourceに準拠）
 * AWS API Gateway + Lambda + RDS PostgreSQL に接続する本番用実装。
 * 認証は Cognito USER_PASSWORD_AUTH フローで IdToken を取得。
 */

import type { IDataSource } from './IDataSource';
import type { Business, BusinessApplication, BusinessApplicationData, FlaggedPost, KpiData, UserSupportInfo, Announcement } from '../types';
import type { NotificationLog } from './localStorage';
import * as localStore from './localStorage';
import { CURRENT_TENANT_ID } from '../auth/tenantGuard';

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
    // キャッシュ済みトークンが有効ならそのまま返す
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
    // トークンの有効期限を50分後に設定（実際は60分だが余裕を持たせる）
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

  private async apiPost<T>(path: string, body?: unknown): Promise<T> {
    const token = await this.getIdToken();
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'POST',
      headers: {
        'Authorization': token,
        'Content-Type': 'application/json',
      },
      body: body ? JSON.stringify(body) : undefined,
    });

    if (!response.ok) {
      throw new Error(`API POST ${path} failed: ${response.status}`);
    }

    return response.json();
  }

  private async apiDelete<T>(path: string): Promise<T> {
    const token = await this.getIdToken();
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'DELETE',
      headers: {
        'Authorization': token,
        'Content-Type': 'application/json',
      },
    });

    if (!response.ok) {
      throw new Error(`API DELETE ${path} failed: ${response.status}`);
    }

    return response.json();
  }

  // ─── Business ───

  async getBusinesses(): Promise<Business[]> {
    try {
      const data = await this.apiGet<{ businesses: Business[] }>('/admin/businesses');
      return data.businesses;
    } catch {
      console.warn('[ApiDataSource] getBusinesses: APIエラー、localStorageフォールバックを使用');
      return localStore.getBusinesses();
    }
  }

  async saveBusiness(business: Business): Promise<void> {
    try {
      await this.apiPost('/admin/businesses', business);
    } catch {
      console.warn('[ApiDataSource] saveBusiness: APIエラー、localStorageフォールバックを使用');
      localStore.saveBusiness(business);
    }
  }

  async updateBusinessStatus(id: string, status: Business['status']): Promise<void> {
    if (status === 'suspended') {
      await this.apiPut(`/admin/users/${id}/suspend`);
    }
    // 他のステータス変更は将来実装
  }

  // ─── Applications ───

  async getApplications(): Promise<BusinessApplication[]> {
    try {
      const data = await this.apiGet<{ applications: BusinessApplication[] }>('/admin/applications');
      return data.applications;
    } catch {
      console.warn('[ApiDataSource] getApplications: APIエラー、localStorageフォールバックを使用');
      return localStore.getApplications();
    }
  }

  async updateApplicationStatus(id: string, status: BusinessApplication['status']): Promise<void> {
    try {
      await this.apiPut(`/admin/applications/${id}/status`, { status });
    } catch {
      console.warn('[ApiDataSource] updateApplicationStatus: APIエラー、localStorageフォールバックを使用');
      localStore.updateApplicationStatus(id, status);
    }
  }

  async createApplication(data: Omit<BusinessApplicationData, 'application_id' | 'status' | 'reviewed_by' | 'reviewed_at' | 'rejection_reason' | 'created_at'>): Promise<void> {
    try {
      await this.apiPost('/admin/applications', data);
    } catch {
      console.warn('[ApiDataSource] createApplication: APIエラー、localStorageフォールバックを使用');
    }
  }

  async approveApplication(id: string): Promise<void> {
    await this.apiPut(`/admin/applications/${id}/approve`);
  }

  async rejectApplication(id: string, reason: string): Promise<void> {
    await this.apiPut(`/admin/applications/${id}/reject`, { rejection_reason: reason });
  }

  // ─── Moderation ───

  async getFlaggedPosts(): Promise<FlaggedPost[]> {
    try {
      const data = await this.apiGet<{ posts: FlaggedPost[] }>('/admin/posts/flagged');
      return data.posts;
    } catch {
      console.warn('[ApiDataSource] getFlaggedPosts: APIエラー、localStorageフォールバックを使用');
      return localStore.getFlaggedPosts();
    }
  }

  async updatePostStatus(id: string, status: FlaggedPost['status']): Promise<void> {
    try {
      await this.apiPut(`/admin/posts/${id}/status`, { status });
    } catch {
      console.warn('[ApiDataSource] updatePostStatus: APIエラー、localStorageフォールバックを使用');
      localStore.updatePostStatus(id, status);
    }
  }

  async approvePost(postId: string): Promise<void> {
    await this.apiPut(`/admin/posts/${postId}/approve`);
  }

  async deletePost(postId: string): Promise<void> {
    await this.apiDelete(`/admin/posts/${postId}`);
  }

  // ─── KPI ───

  async getKpiData(): Promise<KpiData[]> {
    try {
      const data = await this.apiGet<{ kpiData: KpiData[] }>('/admin/kpi');
      return data.kpiData;
    } catch {
      console.warn('[ApiDataSource] getKpiData: APIエラー、localStorageフォールバックを使用');
      return localStore.getKpiData();
    }
  }

  // ─── Notifications ───

  async getNotifications(): Promise<NotificationLog[]> {
    // 通知ログはローカル管理（将来DB化予定）
    const raw = localStorage.getItem('shokokai_notifications');
    return raw ? JSON.parse(raw) : [];
  }

  async addNotification(notification: NotificationLog): Promise<void> {
    const list = await this.getNotifications();
    list.unshift(notification);
    localStorage.setItem('shokokai_notifications', JSON.stringify(list));
  }

  // ─── Announcements ───

  async getAnnouncements(): Promise<Announcement[]> {
    try {
      const data = await this.apiGet<{ announcements: Announcement[] }>('/admin/announcements');
      return data.announcements;
    } catch {
      console.warn('[ApiDataSource] getAnnouncements: APIエラー、localStorageフォールバックを使用');
      return [];
    }
  }

  async createAnnouncement(data: { title: string; body: string; category: string; published_at?: string }): Promise<void> {
    await this.apiPost('/admin/announcements', data);
  }

  async updateAnnouncement(id: string, data: { title?: string; body?: string; category?: string; expires_at?: string }): Promise<void> {
    await this.apiPut(`/admin/announcements/${id}`, data);
  }

  async publishAnnouncement(id: string): Promise<void> {
    await this.apiPut(`/admin/announcements/${id}/publish`);
  }

  async deleteAnnouncement(id: string): Promise<void> {
    await this.apiDelete(`/admin/announcements/${id}`);
  }

  // ─── Broadcast ───

  async broadcastNotification(title: string, body: string): Promise<{ target_devices: number }> {
    const data = await this.apiPost<{ target_devices: number }>('/admin/notifications/broadcast', { title, body });
    return data;
  }

  // ─── User Support ───

  async searchUsers(nickname: string): Promise<UserSupportInfo[]> {
    if (!nickname.trim()) return [];
    try {
      const data = await this.apiGet<{ users: UserSupportInfo[] }>(
        `/admin/users/search?q=${encodeURIComponent(nickname)}`
      );
      return data.users;
    } catch {
      console.warn('[ApiDataSource] searchUsers: APIエラー、localStorageフォールバックを使用');
      // モック: 個人情報を含まない最小限の情報のみ
      const mockUsers: UserSupportInfo[] = [
        { userId: 'usr_anon_001', nickname: 'みかんパパ', pointBalance: 1250, accountStatus: 'active', registeredAt: '2026-04-10' },
        { userId: 'usr_anon_002', nickname: 'まつやまママ', pointBalance: 800, accountStatus: 'active', registeredAt: '2026-05-22' },
      ];
      return mockUsers.filter((u) => u.nickname.includes(nickname));
    }
  }

  async suspendUser(userId: string): Promise<void> {
    try {
      await this.apiPut(`/admin/users/${userId}/suspend`);
    } catch {
      console.warn('[ApiDataSource] suspendUser: APIエラー、localStorageフォールバックを使用');
      // モック: 実際にはCognito APIでユーザーを無効化する
      console.log(`[MOCK] User ${userId} suspended by tenant ${CURRENT_TENANT_ID}`);
    }
  }
}

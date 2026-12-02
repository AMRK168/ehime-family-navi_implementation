/**
 * localStorage実装のデータソース（IDataSourceに準拠）
 * デモ・プレゼン用。本番ではApiDataSourceに差し替える。
 */

import type { IDataSource } from './IDataSource';
import type { Business, BusinessApplication, BusinessApplicationData, FlaggedPost, KpiData, UserSupportInfo, Announcement } from '../types';
import type { NotificationLog } from './localStorage';
import * as store from './localStorage';
import { CURRENT_TENANT_ID } from '../auth/tenantGuard';

const ANNOUNCEMENTS_KEY = 'shokokai_announcements';

export class LocalStorageDataSource implements IDataSource {
  async getBusinesses(): Promise<Business[]> {
    return store.getBusinesses();
  }

  async saveBusiness(business: Business): Promise<void> {
    store.saveBusiness(business);
  }

  async updateBusinessStatus(id: string, status: Business['status']): Promise<void> {
    store.updateBusinessStatus(id, status);
  }

  async getApplications(): Promise<BusinessApplication[]> {
    return store.getApplications();
  }

  async updateApplicationStatus(id: string, status: BusinessApplication['status']): Promise<void> {
    store.updateApplicationStatus(id, status);
  }

  async createApplication(data: Omit<BusinessApplicationData, 'application_id' | 'status' | 'reviewed_by' | 'reviewed_at' | 'rejection_reason' | 'created_at'>): Promise<void> {
    // モック: BusinessApplication形式でlocalStorageに追加
    const newApp: BusinessApplication = {
      id: `app_${Date.now()}`,
      applicantName: data.representative_name,
      businessType: data.business_type || '未設定',
      requestedTier: (data.requested_tier as BusinessApplication['requestedTier']) || 'tier1',
      description: data.description || '',
      appliedAt: new Date().toISOString().slice(0, 10),
      status: 'pending',
    };
    const list = store.getApplications();
    list.push(newApp);
    localStorage.setItem('shokokai_applications', JSON.stringify(list));
  }

  async approveApplication(id: string): Promise<void> {
    store.updateApplicationStatus(id, 'approved');
  }

  async rejectApplication(id: string, _reason: string): Promise<void> {
    store.updateApplicationStatus(id, 'rejected');
  }

  async getFlaggedPosts(): Promise<FlaggedPost[]> {
    return store.getFlaggedPosts();
  }

  async updatePostStatus(id: string, status: FlaggedPost['status']): Promise<void> {
    store.updatePostStatus(id, status);
  }

  async approvePost(postId: string): Promise<void> {
    store.updatePostStatus(postId, 'approved');
  }

  async deletePost(postId: string): Promise<void> {
    store.updatePostStatus(postId, 'deleted');
  }

  async getKpiData(): Promise<KpiData[]> {
    return store.getKpiData();
  }

  async getNotifications(): Promise<NotificationLog[]> {
    return store.getNotifications();
  }

  async addNotification(notification: NotificationLog): Promise<void> {
    store.addNotification(notification);
  }

  // ─── Announcements ───

  async getAnnouncements(): Promise<Announcement[]> {
    const raw = localStorage.getItem(ANNOUNCEMENTS_KEY);
    return raw ? JSON.parse(raw) : [];
  }

  async createAnnouncement(data: { title: string; body: string; category: string; published_at?: string }): Promise<void> {
    const list = await this.getAnnouncements();
    const newAnnouncement: Announcement = {
      announcement_id: `ann_${Date.now()}`,
      title: data.title,
      body: data.body,
      category: data.category as Announcement['category'],
      is_published: false,
      published_at: data.published_at || null,
      expires_at: null,
      created_by: CURRENT_TENANT_ID,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    list.unshift(newAnnouncement);
    localStorage.setItem(ANNOUNCEMENTS_KEY, JSON.stringify(list));
  }

  async updateAnnouncement(id: string, data: { title?: string; body?: string; category?: string; expires_at?: string }): Promise<void> {
    const list = await this.getAnnouncements();
    const ann = list.find((a) => a.announcement_id === id);
    if (ann) {
      if (data.title !== undefined) ann.title = data.title;
      if (data.body !== undefined) ann.body = data.body;
      if (data.category !== undefined) ann.category = data.category as Announcement['category'];
      if (data.expires_at !== undefined) ann.expires_at = data.expires_at;
      ann.updated_at = new Date().toISOString();
      localStorage.setItem(ANNOUNCEMENTS_KEY, JSON.stringify(list));
    }
  }

  async publishAnnouncement(id: string): Promise<void> {
    const list = await this.getAnnouncements();
    const ann = list.find((a) => a.announcement_id === id);
    if (ann) {
      ann.is_published = true;
      ann.published_at = new Date().toISOString();
      ann.updated_at = new Date().toISOString();
      localStorage.setItem(ANNOUNCEMENTS_KEY, JSON.stringify(list));
    }
  }

  async deleteAnnouncement(id: string): Promise<void> {
    const list = await this.getAnnouncements();
    const filtered = list.filter((a) => a.announcement_id !== id);
    localStorage.setItem(ANNOUNCEMENTS_KEY, JSON.stringify(filtered));
  }

  // ─── Broadcast ───

  async broadcastNotification(title: string, body: string): Promise<{ target_devices: number }> {
    // モック: ランダムなデバイス数を返す
    const notification: NotificationLog = {
      id: `notif_${Date.now()}`,
      title,
      body,
      sentAt: new Date().toLocaleString('ja-JP'),
      target: '全ユーザー',
      status: 'sent',
    };
    store.addNotification(notification);
    return { target_devices: Math.floor(Math.random() * 500) + 100 };
  }

  // ─── User Support ───

  async searchUsers(nickname: string): Promise<UserSupportInfo[]> {
    const mockUsers: UserSupportInfo[] = [
      { userId: 'usr_anon_001', nickname: 'みかんパパ', pointBalance: 1250, accountStatus: 'active', registeredAt: '2026-04-10' },
      { userId: 'usr_anon_002', nickname: 'まつやまママ', pointBalance: 800, accountStatus: 'active', registeredAt: '2026-05-22' },
    ];
    if (!nickname.trim()) return [];
    return mockUsers.filter((u) => u.nickname.includes(nickname));
  }

  async suspendUser(userId: string): Promise<void> {
    console.log(`[MOCK] User ${userId} suspended by tenant ${CURRENT_TENANT_ID}`);
  }
}

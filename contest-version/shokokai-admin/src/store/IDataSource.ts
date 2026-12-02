/**
 * データソース抽象インターフェース
 *
 * 【設計意図】
 * - localStorage実装（デモ用）とAPI実装（本番用）を差し替え可能にする
 * - 本番移行時は ApiDataSource を作成し、環境変数で切り替えるだけで動く
 * - 全メソッドがPromiseを返すため、API呼び出し（非同期）にも対応
 *
 * 【権限に関する注意】
 * - 商工会用のIDataSourceは個人情報に関するメソッドを一切持たない
 * - ユーザーの行動履歴・メールアドレス・住所を返すメソッドは存在しない
 * - これはインターフェースレベルでの個人情報保護である
 */

import type { Business, BusinessApplication, BusinessApplicationData, FlaggedPost, KpiData, UserSupportInfo, Announcement } from '../types';
import type { NotificationLog } from './localStorage';

export interface IDataSource {
  // ─── Business ───
  getBusinesses(): Promise<Business[]>;
  saveBusiness(business: Business): Promise<void>;
  updateBusinessStatus(id: string, status: Business['status']): Promise<void>;

  // ─── Applications ───
  getApplications(): Promise<BusinessApplication[]>;
  updateApplicationStatus(id: string, status: BusinessApplication['status']): Promise<void>;
  createApplication(data: Omit<BusinessApplicationData, 'application_id' | 'status' | 'reviewed_by' | 'reviewed_at' | 'rejection_reason' | 'created_at'>): Promise<void>;
  approveApplication(id: string): Promise<void>;
  rejectApplication(id: string, reason: string): Promise<void>;

  // ─── Moderation ───
  getFlaggedPosts(): Promise<FlaggedPost[]>;
  updatePostStatus(id: string, status: FlaggedPost['status']): Promise<void>;
  approvePost(postId: string): Promise<void>;
  deletePost(postId: string): Promise<void>;

  // ─── KPI ───
  getKpiData(): Promise<KpiData[]>;

  // ─── Notifications ───
  getNotifications(): Promise<NotificationLog[]>;
  addNotification(notification: NotificationLog): Promise<void>;

  // ─── Announcements ───
  getAnnouncements(): Promise<Announcement[]>;
  createAnnouncement(data: { title: string; body: string; category: string; published_at?: string }): Promise<void>;
  updateAnnouncement(id: string, data: { title?: string; body?: string; category?: string; expires_at?: string }): Promise<void>;
  publishAnnouncement(id: string): Promise<void>;
  deleteAnnouncement(id: string): Promise<void>;

  // ─── Broadcast ───
  broadcastNotification(title: string, body: string): Promise<{ target_devices: number }>;

  // ─── User Support（最小限の情報のみ。個人情報は含まない） ───
  searchUsers(nickname: string): Promise<UserSupportInfo[]>;
  suspendUser(userId: string): Promise<void>;
}

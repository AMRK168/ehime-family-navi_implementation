/**
 * localStorage ベースのデータストア
 * ブラウザ内でデータを永続化。サーバー不要。
 * 初回アクセス時にモックデータで初期化される。
 */

import { mockBusinesses, mockApplications, mockFlaggedPosts, mockKpiData } from '../data/mockData';
import type { Business, BusinessApplication, FlaggedPost, KpiData } from '../types';

const KEYS = {
  businesses: 'shokokai_businesses',
  applications: 'shokokai_applications',
  flaggedPosts: 'shokokai_flagged_posts',
  kpiData: 'shokokai_kpi_data',
  notifications: 'shokokai_notifications',
  initialized: 'shokokai_initialized',
} as const;

/** 初期化（モックデータをlocalStorageに書き込む） */
export function initializeStore(): void {
  if (localStorage.getItem(KEYS.initialized)) return;
  localStorage.setItem(KEYS.businesses, JSON.stringify(mockBusinesses));
  localStorage.setItem(KEYS.applications, JSON.stringify(mockApplications));
  localStorage.setItem(KEYS.flaggedPosts, JSON.stringify(mockFlaggedPosts));
  localStorage.setItem(KEYS.kpiData, JSON.stringify(mockKpiData));
  localStorage.setItem(KEYS.notifications, JSON.stringify([]));
  localStorage.setItem(KEYS.initialized, 'true');
}

// ─── Business CRUD ───

export function getBusinesses(): Business[] {
  const raw = localStorage.getItem(KEYS.businesses);
  return raw ? JSON.parse(raw) : [];
}

export function saveBusiness(business: Business): void {
  const list = getBusinesses();
  const idx = list.findIndex((b) => b.id === business.id);
  if (idx >= 0) list[idx] = business;
  else list.push(business);
  localStorage.setItem(KEYS.businesses, JSON.stringify(list));
}

export function updateBusinessStatus(id: string, status: Business['status']): void {
  const list = getBusinesses();
  const biz = list.find((b) => b.id === id);
  if (biz) {
    biz.status = status;
    localStorage.setItem(KEYS.businesses, JSON.stringify(list));
  }
}

// ─── Application CRUD ───

export function getApplications(): BusinessApplication[] {
  const raw = localStorage.getItem(KEYS.applications);
  return raw ? JSON.parse(raw) : [];
}

export function updateApplicationStatus(id: string, status: BusinessApplication['status']): void {
  const list = getApplications();
  const app = list.find((a) => a.id === id);
  if (app) {
    app.status = status;
    localStorage.setItem(KEYS.applications, JSON.stringify(list));
  }
}

// ─── Flagged Posts CRUD ───

export function getFlaggedPosts(): FlaggedPost[] {
  const raw = localStorage.getItem(KEYS.flaggedPosts);
  return raw ? JSON.parse(raw) : [];
}

export function updatePostStatus(id: string, status: FlaggedPost['status']): void {
  const list = getFlaggedPosts();
  const post = list.find((p) => p.id === id);
  if (post) {
    post.status = status;
    localStorage.setItem(KEYS.flaggedPosts, JSON.stringify(list));
  }
}

// ─── KPI Data ───

export function getKpiData(): KpiData[] {
  const raw = localStorage.getItem(KEYS.kpiData);
  return raw ? JSON.parse(raw) : [];
}

// ─── Notifications ───

export interface NotificationLog {
  id: string;
  title: string;
  body: string;
  sentAt: string;
  target: string;
  status: 'sent' | 'scheduled';
}

export function getNotifications(): NotificationLog[] {
  const raw = localStorage.getItem(KEYS.notifications);
  return raw ? JSON.parse(raw) : [];
}

export function addNotification(notification: NotificationLog): void {
  const list = getNotifications();
  list.unshift(notification);
  localStorage.setItem(KEYS.notifications, JSON.stringify(list));
}

// ─── ストアリセット（デバッグ用） ───

export function resetStore(): void {
  Object.values(KEYS).forEach((key) => localStorage.removeItem(key));
  initializeStore();
}

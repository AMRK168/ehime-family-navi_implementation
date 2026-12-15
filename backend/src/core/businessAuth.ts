import type { AuthedCtx } from './context.js';
import { forbidden, notFound } from './http.js';
import type { Tables } from './tables.js';
import type { Business, EventRecord } from './types.js';

// 事業者の権限の判定(business_listing_spec_v2.md 4.3)。
// 判定に使うのは API Gateway / ローカルサーバーが検証したゲスト ID(c.userId)だけ。アプリから送られる事業者 ID は使わない。

/** そのゲストがメンバーになっている、有効な事業者。無ければ null。 */
export async function findBusinessOf(tables: Tables, userId: string): Promise<Business | null> {
  const all = await tables.businesses.scan();
  return all.find((b) => b.status === 'active' && b.memberUserIds.includes(userId)) ?? null;
}

/** 事業者のメンバーでなければ 403。 */
export async function requireBusiness(c: AuthedCtx): Promise<Business> {
  const b = await findBusinessOf(c.deps.tables, c.userId);
  if (!b) throw forbidden('事業者として承認されたアカウントではありません');
  return b;
}

/**
 * 自分の事業者のイベントだけ返す。他の事業者のイベント・AI 収集のイベント・存在しないイベントは、
 * どれも同じ 404 にする(他の事業者のイベントがあることも分からないようにする)。
 */
export async function requireOwnedEvent(c: AuthedCtx, business: Business, eventId: string): Promise<EventRecord> {
  const e = await c.deps.tables.events.get(eventId);
  if (!e || e.source !== 'user_submitted' || e.ownerBusinessId !== business.businessId) {
    throw notFound('イベントが見つかりませんでした');
  }
  return e;
}

import { findBusinessOf } from '../businessAuth.js';
import { BUSINESS_LINK_FAILURE_WINDOW_MINUTES, BUSINESS_LINK_MAX_FAILURES } from '../constants.js';
import type { AuthedCtx } from '../context.js';
import { ApiError, ok, type ApiResponse } from '../http.js';
import { normalizeCode } from '../ids.js';
import type { Guest } from '../types.js';
import { asObject, reqString } from '../validation.js';

// 事業者の権限の確認と、引き継ぎコードの入力(business_listing_spec_v2.md 4.2・4.4)。

/** この端末(ゲスト)が事業者のメンバーか。アプリはこれで「掲載管理」タブを出す。事業者名などの運営用の情報は返さない。 */
export async function me(c: AuthedCtx): Promise<ApiResponse> {
  const b = await findBusinessOf(c.deps.tables, c.userId);
  return ok({ isBusiness: b !== null });
}

const invalid = () => new ApiError('NOT_FOUND', 404, 'コードが見つからないか、期限が切れています');

/** 失敗の記録。数える期間を過ぎていれば数え直す。 */
function failuresOf(g: Guest | null | undefined, now: number): { count: number; since: string } {
  const f = g?.linkFailures;
  if (!f || now - Date.parse(f.since) > BUSINESS_LINK_FAILURE_WINDOW_MINUTES * 60_000) return { count: 0, since: new Date(now).toISOString() };
  return f;
}

/**
 * 引き継ぎコードを入力して、この端末を事業者のメンバーにする。
 * 1回限り・期限つき。失敗が続いたら、しばらく受け付けない(429)。
 */
export async function redeem(c: AuthedCtx): Promise<ApiResponse> {
  const now = Date.now();
  const { guests, businessLinks, businesses } = c.deps.tables;
  const guest = await guests.get(c.userId);
  const failures = failuresOf(guest, now);
  if (failures.count >= BUSINESS_LINK_MAX_FAILURES) {
    throw new ApiError('RATE_LIMITED', 429, '入力の失敗が続いたため、しばらくしてからお試しください');
  }
  const fail = async (): Promise<never> => {
    const base: Guest = guest ?? { userId: c.userId, createdAt: new Date(now).toISOString(), lastSeenAt: new Date(now).toISOString() };
    await guests.put({ ...base, linkFailures: { count: failures.count + 1, since: failures.since } });
    throw invalid();
  };

  const code = normalizeCode(reqString(asObject(c.body), 'code', 40));
  const link = await businessLinks.get(code);
  if (!link || link.usedAt || Date.parse(link.expiresAt) < now) return fail();
  const business = await businesses.get(link.businessId);
  if (!business || business.status !== 'active') return fail();

  const at = new Date(now).toISOString();
  await businessLinks.put({ ...link, usedAt: at, usedByUserId: c.userId });
  if (!business.memberUserIds.includes(c.userId)) {
    await businesses.put({ ...business, memberUserIds: [...business.memberUserIds, c.userId], lastActiveAt: at });
  }
  if (guest?.linkFailures) {
    const { linkFailures: _, ...rest } = guest;
    await guests.put(rest);
  }
  return ok({ isBusiness: true });
}

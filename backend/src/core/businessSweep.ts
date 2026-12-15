import { BUSINESS_INACTIVE_DAYS } from './constants.js';
import type { Tables } from './tables.js';

/**
 * 事業者の権限の失効(business_listing_spec_v2.md 4.5)。毎日の収集のあとに動かす。
 * メンバーのゲストの lastSeenAt の最大を lastActiveAt にし、そこから BUSINESS_INACTIVE_DAYS を過ぎた事業者は、
 * メンバーを空にして revoked にする。連絡先(電話)も消す。掲載イベントのデータは残す。
 */
export async function sweepBusinesses(tables: Tables, now: Date): Promise<{ checked: number; revoked: number }> {
  const limitMs = BUSINESS_INACTIVE_DAYS * 24 * 3600_000;
  let checked = 0;
  let revoked = 0;
  for (const b of await tables.businesses.scan()) {
    if (b.status !== 'active') continue;
    checked++;
    let last = b.lastActiveAt;
    for (const userId of b.memberUserIds) {
      const seen = (await tables.guests.get(userId))?.lastSeenAt;
      if (seen && seen > last) last = seen;
    }
    if (now.getTime() - Date.parse(last) > limitMs) {
      await tables.businesses.put({ ...b, status: 'revoked', memberUserIds: [], contactPhone: null, lastActiveAt: last, revokedAt: now.toISOString() });
      // 掲載も非公開にする(掲載期間が残っていても、管理する人がいないため)。データは残す。
      for (const e of await tables.events.scan()) {
        if (e.ownerBusinessId === b.businessId && !e.businessSuspended) await tables.events.put({ ...e, businessSuspended: true });
      }
      revoked++;
    } else if (last !== b.lastActiveAt) {
      await tables.businesses.put({ ...b, lastActiveAt: last });
    }
  }
  return { checked, revoked };
}

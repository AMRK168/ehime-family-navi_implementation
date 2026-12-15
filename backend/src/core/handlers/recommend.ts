import type { AuthedCtx } from '../context.js';
import { eventSpan, todayJst } from '../dates.js';
import { isPublished, toEventView } from '../eventView.js';
import { ok, type ApiResponse } from '../http.js';
import { parseLimit } from '../pagination.js';
import { affinityOf, profileOf, scoreEvent } from '../personalization.js';
import { nextOpenDay } from '../schedule.js';

/*
 * おすすめ(requirements.md D5・15章)。外部のAIは使わない、説明できるルールの集計。
 * スコアの内訳・重みは personalization.ts。
 *
 * 使う情報(すべて任意。無ければその項目は加点しない):
 *   - 属性: 興味カテゴリ、子どもの有無と年齢帯、お住まいの市町、年代(PUT /attributes)
 *   - 参加履歴: 自分の来訪記録と、有効な予約(GET /visits、GET /reservations と同じデータ)
 * 他の利用者の情報は使わない。掲載申請の連絡先は一切参照しない。
 *
 * 来訪済み・予約中のイベントは出さない(すでに行く/行ったものを薦めない)。
 * 同点は開催日、さらに eventId の順で安定化する。
 * 各イベントに recommendReasons(最大2つ)を付ける。理由が無ければ付けない。
 */
export async function recommend(c: AuthedCtx): Promise<ApiResponse> {
  const limit = parseLimit(c.query.limit, 10);
  const today = todayJst();
  const { attributes, visits, reservations, events } = c.deps.tables;

  const [attrs, myVisits, myReservations, allEvents] = await Promise.all([
    attributes.get(c.userId),
    visits.query(c.userId),
    reservations.query(c.userId),
    events.scan(),
  ]);
  const profile = profileOf(attrs);
  const affinity = affinityOf(myVisits, myReservations, new Map(allEvents.map((e) => [e.eventId, e])), today);

  const ranked = allEvents
    .filter(isPublished)
    .filter((e) => !affinity.seen.has(e.eventId))
    // これから行ける日(開催日)が残っているものだけ。
    .filter((e) => eventSpan(e.startDate, e.endDate) === null || nextOpenDay(e, today) !== null)
    .map((e) => ({ e, ...scoreEvent(e, today, profile, affinity) }))
    .sort((a, b) =>
      b.score - a.score ||
      (eventSpan(a.e.startDate, a.e.endDate)?.start ?? '9999').localeCompare(eventSpan(b.e.startDate, b.e.endDate)?.start ?? '9999') ||
      a.e.eventId.localeCompare(b.e.eventId));

  return ok(
    ranked.slice(0, limit).map((r) => ({
      ...toEventView(r.e, c),
      ...(r.reasons.length > 0 ? { recommendReasons: r.reasons } : {}),
    })),
  );
}

import type { AuthedCtx } from '../context.js';
import { eventSpan, isRealDate } from '../dates.js';
import { isPublished, unpublishedNotice } from '../eventView.js';
import { ApiError, badRequest, notFound, ok, type ApiResponse } from '../http.js';
import { newId } from '../ids.js';
import { isOpenDay } from '../schedule.js';
import type { EventRecord } from '../types.js';
import { asObject, reqString } from '../validation.js';

const MONTH_RE = /^\d{4}-(0[1-9]|1[0-2])$/;

/** 有効な予約のみ返す(キャンセル済みはスケジュールから外す)。 */
export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const month = c.query.month;
  if (month !== undefined && month !== '' && !MONTH_RE.test(month)) throw badRequest('month は YYYY-MM で指定してください');

  const mine = (await c.deps.tables.reservations.query(c.userId))
    .filter((r) => r.status === 'active')
    .filter((r) => !month || r.reservedDate.startsWith(month))
    .sort((a, b) => a.reservedDate.localeCompare(b.reservedDate) || a.createdAt.localeCompare(b.createdAt));

  const events = new Map<string, EventRecord>();
  for (const eventId of new Set(mine.map((r) => r.eventId))) {
    const e = await c.deps.tables.events.get(eventId);
    if (e) events.set(eventId, e);
  }
  return ok(mine.map((r) => {
    const e = events.get(r.eventId);
    return {
      reservationId: r.reservationId,
      eventId: r.eventId,
      eventTitle: e?.title ?? r.eventTitle,
      reservedDate: r.reservedDate,
      status: r.status,
      createdAt: r.createdAt,
      // 予約の後に掲載者がお休みにした日・取り下げた掲載(business_listing_spec_v2.md 3.4)。利用者の連絡先は無いので、ここで知らせる。
      dayClosed: e !== undefined && (!isPublished(e) || !isOpenDay(e, r.reservedDate)),
      // イベントそのものが見られなくなった理由(cancelled = 中止、ended = 掲載の終了)。公開中なら null。
      eventNotice: e === undefined ? 'ended' : unpublishedNotice(e),
    };
  }));
}

export async function create(c: AuthedCtx): Promise<ApiResponse> {
  const body = asObject(c.body);
  const eventId = reqString(body, 'eventId', 100);
  const reservedDate = reqString(body, 'reservedDate', 10);
  if (!isRealDate(reservedDate)) throw badRequest('reservedDate は実在する日付を YYYY-MM-DD で指定してください');

  const event = await c.deps.tables.events.get(eventId);
  if (!event || !isPublished(event)) throw notFound('イベントが見つかりませんでした');

  const span = eventSpan(event.startDate, event.endDate);
  if (!span) throw badRequest('開催日が未定のイベントは予定に入れられません');
  if (reservedDate < span.start || reservedDate > span.end) throw badRequest('選んだ日がイベントの開催期間外です');
  if (event.displayDeadline && reservedDate > event.displayDeadline) throw badRequest('選んだ日が掲載期限を過ぎています');
  if (!isOpenDay(event, reservedDate)) throw badRequest('選んだ日はイベントのお休みの日です');

  const mine = await c.deps.tables.reservations.query(c.userId);
  if (mine.some((r) => r.status === 'active' && r.eventId === eventId && r.reservedDate === reservedDate)) {
    throw new ApiError('DUPLICATE_RESERVATION', 409, 'この日はすでに予定に入れています');
  }

  const reservationId = newId('rsv');
  await c.deps.tables.reservations.put({
    userId: c.userId,
    reservationId,
    eventId,
    eventTitle: event.title,
    reservedDate,
    status: 'active',
    createdAt: new Date().toISOString(),
  });
  return ok({ reservationId, status: 'active' }, 201);
}

/** すでにキャンセル済みの予約は、そのまま cancelled を返す。 */
export async function cancel(c: AuthedCtx): Promise<ApiResponse> {
  const reservationId = c.params.reservationId as string;
  const found = await c.deps.tables.reservations.get(c.userId, reservationId);
  if (!found) throw notFound('予定が見つかりませんでした');
  if (found.status === 'active') {
    await c.deps.tables.reservations.put({ ...found, status: 'cancelled', cancelledAt: new Date().toISOString() });
  }
  return ok({ reservationId, status: 'cancelled' });
}

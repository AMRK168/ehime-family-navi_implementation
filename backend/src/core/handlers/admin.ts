import { SUBMISSION_STATUSES, MUNICIPALITY_NAMES } from '../constants.js';
import type { Ctx } from '../context.js';
import { addDays, isRealDate, jstDateOf, todayJst } from '../dates.js';
import { keepRecurrence } from '../eventFields.js';
import { DAILY, requireOpenDates, type Recurrence } from '../recurrence.js';
import { UNKNOWN_HOURS } from '../schedule.js';
import { findBusinessOf } from '../businessAuth.js';
import { coordsFields, inEhime, parseOptionalCoordinates } from '../geo.js';
import { badRequest, conflict, notFound, ok, type ApiResponse } from '../http.js';
import { buildImageUrl } from '../images.js';
import { newId } from '../ids.js';
import { municipalityFromText } from '../personalization.js';
import { postMessage } from '../threads.js';
import type { LatLng } from '../../ports/geocoder.js';
import type { Business, EventDraft, EventRecord, Submission } from '../types.js';
import { isObject, optString, reqOneOf } from '../validation.js';

/** 申請一覧。連絡先を含む(運営確認用)ので /admin 配下だけで返す。 */
export async function listSubmissions(c: Ctx): Promise<ApiResponse> {
  const status = c.query.status ? reqOneOf(c.query.status, SUBMISSION_STATUSES, 'status') : undefined;
  const all = await c.deps.tables.submissions.scan();
  return ok(all.filter((s) => !status || s.status === status).sort((a, b) => b.createdAt.localeCompare(a.createdAt)));
}

/** JST の HH:MM(日時の文字列から)。時刻が無ければ null。 */
function jstTimeOf(value: string): string | null {
  if (!value.includes('T')) return null;
  const ms = Date.parse(/(Z|[+-]\d{2}:\d{2})$/.test(value) ? value : `${value}+09:00`);
  return Number.isNaN(ms) ? null : new Date(ms + 9 * 3600_000).toISOString().slice(11, 16);
}

/**
 * 旧い申請画面(2026-12-03 より前)の申請を、今の形に直す。日時は日付にし、開始・終了の時刻があれば「毎日同じ時間」にする。
 * 料金帯は選んでいないので unknown(承認後に変更の申請で直せる)。
 */
export function normalizeLegacyDraft(d: EventDraft): EventDraft {
  if (d.priceBand && d.hours && d.recurrence && isRealDate(d.startDate) && isRealDate(d.endDate)) return d;
  const startDate = jstDateOf(d.startDate) ?? d.startDate;
  const endDate = jstDateOf(d.endDate) ?? startDate;
  const open = jstTimeOf(d.startDate);
  const close = jstTimeOf(d.endDate);
  return {
    ...d,
    startDate,
    endDate: endDate < startDate ? startDate : endDate,
    priceBand: d.priceBand ?? 'unknown',
    recurrence: d.recurrence ?? DAILY,
    openDates: d.openDates ?? [],
    reservationRequired: d.reservationRequired ?? null,
    hours: d.hours ?? (open && close && open < close ? { mode: 'daily', slots: [{ open, close }] } : UNKNOWN_HOURS),
    closedDates: d.closedDates ?? [],
    hoursNote: d.hoursNote ?? null,
  };
}

interface Period {
  startDate: string;
  endDate: string;
  expiresAt: string;
  /** 終了日を掲載期間の上限に合わせて縮めたか */
  clamped: boolean;
  closedDates: string[];
  recurrence: Recurrence;
  openDates: string[];
}

/** 掲載期間(承認日 + LISTING_MAX_DAYS)。終了日が上限を超えていれば上限に合わせる。開始日が上限より後なら 400。 */
function periodFor(s: Submission, c: Ctx, today: string): Period {
  const expiresAt = addDays(today, c.deps.config.listingMaxDays);
  const d = s.eventDraft;
  if (d.startDate > expiresAt) throw badRequest(`開始日が掲載期間の上限(${expiresAt})より後のため承認できません`);
  const clamped = d.endDate > expiresAt;
  const endDate = clamped ? expiresAt : d.endDate;
  const closedDates = d.closedDates.filter((x) => x <= endDate);
  // 開催日は承認時の期間で展開し直す(旧い申請画面の申請・上限に縮めた申請も同じ形にする)。
  const recurrence = keepRecurrence(d.recurrence, d.startDate, endDate);
  const openDates = requireOpenDates({ startDate: d.startDate, endDate, recurrence, hours: d.hours, closedDates });
  return { startDate: d.startDate, endDate, expiresAt, clamped, closedDates, recurrence, openDates };
}

function buildEvent(s: Submission, c: Ctx, eventId: string, businessId: string, now: string, period: Period, coords: LatLng | null): EventRecord {
  const d = s.eventDraft;
  const event: EventRecord = {
    eventId,
    title: d.title,
    description: d.description,
    locationName: d.locationName,
    latitude: coords?.lat ?? null,
    longitude: coords?.lng ?? null,
    startDate: period.startDate,
    endDate: period.endDate,
    category: 'other',
    imageKey: d.imageKey,
    imageUrl: d.imageKey ? buildImageUrl(c.deps.config.assetBaseUrl, d.imageKey, c.req.origin) : null,
    source: 'user_submitted',
    sourceSiteId: null,
    sourceUrl: null,
    displayDeadline: period.endDate,
    completeness: 'full',
    missingFields: [],
    submissionStatus: 'published',
    priceBand: d.priceBand,
    hours: d.hours,
    closedDates: period.closedDates,
    hoursNote: d.hoursNote,
    recurrence: period.recurrence,
    openDates: period.openDates,
    reservationRequired: d.reservationRequired,
    websiteUrl: d.websiteUrl ?? null,
    ownerBusinessId: businessId,
    submissionId: s.submissionId,
    approvedAt: now,
    expiresAt: period.expiresAt,
    createdAt: now,
  };
  const municipality = municipalityFromText(d.locationName);
  if (municipality) event.municipality = municipality;
  // 座標の出どころ・取得日時。自動取得に失敗した場合も、再試行されないよう試みた日時を残す。
  Object.assign(event, coordsFields(coords, now, coords?.source === 'manual' ? undefined : now));
  // 電話番号は掲載許可があるときだけ公開データに入れる。
  if (s.phonePublishAllowed) event.contactPhone = s.applicantContact;
  return event;
}

/** geocoder で locationName から座標を引く。失敗・範囲外・例外はすべて null(承認は止めない)。 */
async function geocodeOrNull(c: Ctx, submissionId: string, locationName: string): Promise<LatLng | null> {
  try {
    const slug = municipalityFromText(locationName);
    const found = await c.deps.geocoder(locationName, slug ? { municipality: MUNICIPALITY_NAMES[slug] } : undefined);
    if (found && Number.isFinite(found.lat) && Number.isFinite(found.lng) && inEhime(found.lat, found.lng)) return found;
    return null;
  } catch (err) {
    console.warn(`[approve] ${submissionId}: ジオコーディングに失敗したため座標なしで承認します:`, err instanceof Error ? err.message : String(err));
    return null;
  }
}

/**
 * 承認で使う事業者(4.2)。
 *  1. ボディの businessId(既存の事業者に追加)
 *  2. 申請したゲストがすでにメンバーの事業者(2件目以降の申請)
 *  3. どちらも無ければ新しい事業者(名前はボディの businessName、無ければ「イベント名 の掲載者」)
 * 申請したゲストは、まだメンバーでなければメンバーに加える。
 */
async function businessFor(c: Ctx, s: Submission, body: Record<string, unknown>, now: string): Promise<{ business: Business; created: boolean }> {
  const { businesses } = c.deps.tables;
  const requested = optString(body, 'businessId', 40);
  let business: Business | null = null;
  if (requested) {
    business = await businesses.get(requested) ?? null;
    if (!business || business.status !== 'active') throw badRequest('指定した事業者が見つからないか、停止されています');
  } else {
    business = await findBusinessOf(c.deps.tables, s.submittedByUserId);
  }
  if (business) {
    if (!business.memberUserIds.includes(s.submittedByUserId)) {
      business = { ...business, memberUserIds: [...business.memberUserIds, s.submittedByUserId], lastActiveAt: now };
    }
    return { business, created: false };
  }
  return {
    created: true,
    business: {
      businessId: newId('biz'),
      name: optString(body, 'businessName', 100) ?? `${s.eventDraft.title} の掲載者`,
      contactPhone: s.applicantContact,
      memberUserIds: [s.submittedByUserId],
      status: 'active',
      createdAt: now,
      lastActiveAt: now,
    },
  };
}

/**
 * 承認: イベント公開 + 申請したゲストに事業者の権限を付ける。二重承認は 409。
 * ボディ(すべて任意): businessId(既存の事業者に追加)/ businessName(新しい事業者の名前)/ latitude・longitude(愛媛県内・両方必須)。
 * 座標の指定が無ければ locationName から自動取得(失敗時 null)。
 */
export async function approve(c: Ctx): Promise<ApiResponse> {
  const submissionId = c.params.id as string;
  const body = isObject(c.body) ? c.body : {};
  const manual = parseOptionalCoordinates(body);
  let submission = await c.deps.tables.submissions.get(submissionId);
  if (!submission) throw notFound('申請が見つかりませんでした');
  if (submission.status !== 'received') throw conflict('この申請はすでに処理済みです');
  submission = { ...submission, eventDraft: normalizeLegacyDraft(submission.eventDraft) };

  const now = new Date().toISOString();
  const period = periodFor(submission, c, todayJst());
  const { business, created } = await businessFor(c, submission, body, now);
  // 運営が指定した座標は manual(期限なし)。自動取得したものは出どころを引き継ぐ(google は28日で更新/削除)。
  const coords: LatLng | null = manual ? { ...manual, source: 'manual' } : await geocodeOrNull(c, submissionId, submission.eventDraft.locationName);
  const eventId = newId('evt');

  await c.deps.tables.businesses.put(business);
  await c.deps.tables.events.put(buildEvent(submission, c, eventId, business.businessId, now, period, coords));
  const published: Submission = { ...submission, status: 'published', eventId, businessId: business.businessId, approvedAt: now };
  await c.deps.tables.submissions.put(published);
  await postMessage(c.deps.tables, published, {
    from: 'system',
    kind: 'status',
    body: `承認しました。掲載を始めました(掲載は ${period.expiresAt} まで)${period.clamped ? '。終了日を掲載期間の上限に合わせました' : ''}`,
  }, now);
  return ok({
    submissionId,
    status: 'published',
    eventId,
    businessId: business.businessId,
    businessCreated: created,
    expiresAt: period.expiresAt,
    endDate: period.endDate,
    endDateClamped: period.clamped,
    latitude: coords?.lat ?? null,
    longitude: coords?.lng ?? null,
  });
}

import type { Ctx } from './context.js';
import { todayJst } from './dates.js';
import { isGoogleCoordsExpired } from './geo.js';
import { buildImageUrl } from './images.js';
import { UNKNOWN_HOURS } from './schedule.js';
import type { EventRecord } from './types.js';

/** 掲載期間(expiresAt)を過ぎたか。expiresAt は掲載の最終日(その日までは公開)。 */
export function isExpired(e: EventRecord, today: string = todayJst()): boolean {
  return e.expiresAt !== undefined && e.expiresAt < today;
}

/** 一般ユーザーに見せてよい状態か。申請中・承認待ち・取り下げ・掲載期間切れ・事業者の停止中・収集の重複は見せない。 */
export function isPublished(e: EventRecord): boolean {
  const status = e.submissionStatus === undefined || e.submissionStatus === 'published';
  return status && !e.businessSuspended && !e.duplicateOf && !e.sourceHidden && !isExpired(e);
}

/**
 * 予定に入れたイベントが見られなくなった理由(予定の一覧で知らせる)。公開中なら null。
 * cancelled = 出典で中止・延期が分かった。ended = 取り下げ・掲載期間の終了・出典から消えた・事業者の停止など。
 */
export function unpublishedNotice(e: EventRecord): 'cancelled' | 'ended' | null {
  if (isPublished(e)) return null;
  return e.sourceHidden?.reason === 'cancelled' ? 'cancelled' : 'ended';
}

/**
 * 保存形式 → API出力。imageKey / ownerBusinessId / sourceSiteId は出さない。
 * contactPhone は保存されている場合のみ出す(掲載は phonePublishAllowed=true のとき、AI 収集は本文に書かれた問い合わせ先)。
 * submissionStatus / approvedAt / expiresAt は掲載管理(/my-listings)のみ。
 */
export function toEventView(e: EventRecord, c: Pick<Ctx, 'req' | 'deps'>, forOwner = false): Record<string, unknown> {
  const imageUrl = e.imageKey
    ? buildImageUrl(c.deps.config.assetBaseUrl, e.imageKey, c.req.origin) ?? e.imageUrl
    : e.imageUrl;
  // 規約上、google 由来の座標は28日を過ぎたら出さない(掃除が遅れても出さないための二重の備え)。
  const hideCoords = isGoogleCoordsExpired(e, new Date());
  const view: Record<string, unknown> = {
    eventId: e.eventId,
    title: e.title,
    description: e.description,
    locationName: e.locationName,
    latitude: hideCoords ? null : e.latitude,
    longitude: hideCoords ? null : e.longitude,
    startDate: e.startDate,
    endDate: e.endDate,
    category: e.category,
    imageUrl,
    source: e.source,
    sourceUrl: e.sourceUrl,
    displayDeadline: e.displayDeadline,
    completeness: e.completeness,
    missingFields: e.missingFields,
    createdAt: e.createdAt,
    // 料金帯・開催時間・お休み(business_listing_spec_v2.md 2・3章)。AI 収集は料金不明・時間未定。
    priceBand: e.priceBand ?? 'unknown',
    hours: e.hours ?? UNKNOWN_HOURS,
    closedDates: e.closedDates ?? [],
    hoursNote: e.hoursNote ?? null,
    // 開催日の決め方と、実際の開催日の一覧。どちらも無ければ期間中毎日(AI 収集など)。
    recurrence: e.recurrence ?? null,
    openDates: e.openDates ?? null,
    reservationRequired: e.reservationRequired ?? null,
    websiteUrl: e.websiteUrl ?? null,
  };
  if (e.contactPhone) view.contactPhone = e.contactPhone;
  // Google の place_id(規約上、期限なしで保存・利用できる)。アプリの「地図でルートを見る」で目的地を正確に指すのに使う。
  if (e.placeId) view.placeId = e.placeId;
  // 市町の識別子(例: matsuyama)。Instagram 投稿文のハッシュタグ(#松山市)に使う。
  if (e.municipality) view.municipality = e.municipality;
  if (forOwner) {
    if (e.submissionStatus) view.submissionStatus = e.submissionStatus;
    if (e.approvedAt) view.approvedAt = e.approvedAt;
    if (e.expiresAt) view.expiresAt = e.expiresAt;
    view.expired = isExpired(e);
  }
  return view;
}

import type { Ctx } from './context.js';
import { isGoogleCoordsExpired } from './geo.js';
import { buildImageUrl } from './images.js';
import type { EventRecord } from './types.js';

/** 一般ユーザーに見せてよい状態か。申請中・承認待ちは見せない。 */
export function isPublished(e: EventRecord): boolean {
  return e.submissionStatus === undefined || e.submissionStatus === 'published';
}

/**
 * 保存形式 → API出力。imageKey / listerCode / sourceSiteId は出さない。
 * contactPhone は保存されている場合のみ出す(保存は phonePublishAllowed=true の掲載に限る)。
 * submissionStatus は /my-listings のみ。
 */
export function toEventView(e: EventRecord, c: Pick<Ctx, 'req' | 'deps'>, includeStatus = false): Record<string, unknown> {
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
  };
  if (e.contactPhone) view.contactPhone = e.contactPhone;
  // Google の place_id(規約上、期限なしで保存・利用できる)。アプリの「地図でルートを見る」で目的地を正確に指すのに使う。
  if (e.placeId) view.placeId = e.placeId;
  // 市町の識別子(例: matsuyama)。Instagram 投稿文のハッシュタグ(#松山市)に使う。
  if (e.municipality) view.municipality = e.municipality;
  if (includeStatus && e.submissionStatus) view.submissionStatus = e.submissionStatus;
  return view;
}

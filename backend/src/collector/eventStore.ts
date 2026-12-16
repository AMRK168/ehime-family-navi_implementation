import { municipalityFromText } from '../core/personalization.js';
import { createHash } from 'node:crypto';
import { jstDateOf } from '../core/dates.js';
import type { EventRecord, SourceSite } from '../core/types.js';
import { coordsFields, type StoredCoords } from '../core/geo.js';
import { dedupeKey, type ValidEvent } from './validate.js';

/** 決定的なID: evt_ + sha1(siteId|title|startDate) の先頭12桁。 */
export function deterministicEventId(siteId: string, title: string, startDate: string): string {
  return `evt_${createHash('sha1').update(`${siteId}|${title}|${startDate}`).digest('hex').slice(0, 12)}`;
}

/** 既存イベントを title+startDate で引くための索引。収集中に追加したものも反映する。 */
export class EventIndex {
  private readonly byKey = new Map<string, EventRecord>();

  constructor(events: EventRecord[]) {
    for (const e of events) this.set(e);
  }

  find(title: string, startDate: string): EventRecord | undefined {
    return this.byKey.get(dedupeKey(title, startDate));
  }

  set(e: EventRecord): void {
    const start = jstDateOf(e.startDate);
    if (start) this.byKey.set(dedupeKey(e.title, start), e);
  }
}

export interface BuildArgs {
  site: SourceSite;
  valid: ValidEvent;
  sourceUrl: string;
  /** 本文で確かめた問い合わせ先の電話番号。 */
  contactPhone?: string | null;
  coords: StoredCoords | null;
  /** 座標の取得を試みた日時(失敗でも入れる)。再利用したときは元の値。 */
  coordsTriedAt?: string;
  existing?: EventRecord;
  now: string;
}

/** 検証済みの1件から保存用イベントを作る。更新時は createdAt と既存の画像を引き継ぐ。 */
export function buildCollectedEvent({ site, valid, sourceUrl, contactPhone, coords, coordsTriedAt, existing, now }: BuildArgs): EventRecord {
  // 市町は場所の文字列から、無ければ収集元の名前(例: 「今治市 今月のイベント情報」)から決める。
  const municipality = municipalityFromText(valid.locationName ?? '') ?? municipalityFromText(site.name);
  return {
    eventId: existing?.eventId ?? deterministicEventId(site.siteId, valid.title, valid.startDate),
    title: valid.title,
    description: valid.description,
    locationName: valid.locationName,
    latitude: coords?.lat ?? null,
    longitude: coords?.lng ?? null,
    startDate: valid.startDate,
    endDate: valid.endDate,
    category: valid.category,
    imageKey: existing?.imageKey ?? null,
    imageUrl: existing?.imageUrl ?? null,
    source: 'ai_collected',
    sourceSiteId: site.siteId,
    sourceUrl,
    displayDeadline: valid.endDate,
    completeness: valid.completeness,
    missingFields: valid.missingFields,
    ...(municipality ? { municipality } : {}),
    ...(contactPhone ? { contactPhone } : {}),
    ...coordsFields(coords, now, coordsTriedAt),
    collectedAt: now,
    createdAt: existing?.createdAt ?? now,
    updatedAt: now,
  };
}

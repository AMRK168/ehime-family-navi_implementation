import { municipalityFromText } from '../core/personalization.js';
import { createHash } from 'node:crypto';
import { jstDateOf } from '../core/dates.js';
import type { EventRecord, SourceSite } from '../core/types.js';
import { coordsFields, type StoredCoords } from '../core/geo.js';
import { dedupeKey, sameEventTitle, type ValidEvent } from './validate.js';

/** 決定的なID: evt_ + sha1(siteId|title|startDate) の先頭12桁。 */
export function deterministicEventId(siteId: string, title: string, startDate: string): string {
  return `evt_${createHash('sha1').update(`${siteId}|${title}|${startDate}`).digest('hex').slice(0, 12)}`;
}

/** 照合に使う、収集した1件の名前と期間。 */
export interface EventProbe {
  siteId: string;
  title: string;
  startDate: string;
  endDate: string;
}

/** 照合の結果。primary を更新し、others は primary の重複として非公開にする。 */
export interface EventMatch {
  primary: EventRecord;
  others: EventRecord[];
}

/**
 * 同じサイトの AI 収集で、同じ催しとみなすか。名前が同じか一方が他方を含み、
 * 開始日が同じか、複数日の催しで終了日が同じ。
 * 開催中の展示で AI が開始日を「今日」にしたり本当の開始日にしたりして、別のイベントが増えていた(2026-12-16)。
 */
function sameCollected(e: EventRecord, p: EventProbe): boolean {
  if (e.source !== 'ai_collected' || e.sourceSiteId !== p.siteId || !sameEventTitle(e.title, p.title)) return false;
  const start = jstDateOf(e.startDate);
  const end = jstDateOf(e.endDate);
  // 1日だけの催しと期間の催しはまとめない(例: イルミネーションの期間と、その初日の打ち上げ花火)。
  const multi = start !== end;
  if (multi !== (p.startDate !== p.endDate)) return false;
  return start === p.startDate || (multi && end === p.endDate);
}

/**
 * 既存イベントを引くための索引。収集中に追加・更新したものも反映する。
 * 重複として非公開にしたもの(duplicateOf)は引かない。
 */
export class EventIndex {
  private readonly byKey = new Map<string, EventRecord>();
  private readonly all = new Map<string, EventRecord>();

  constructor(events: EventRecord[]) {
    for (const e of events) this.set(e);
  }

  /** 名前+開始日が同じもの(サイトを問わない。掲載も含む)。 */
  find(title: string, startDate: string): EventRecord | undefined {
    return this.byKey.get(dedupeKey(title, startDate));
  }

  /**
   * 収集した1件に当たる既存のイベント。名前+開始日が同じものを先に使い、無ければ同じサイトの同じ催し。
   * 同じ催しが複数あれば、最後に更新したものを primary にする。
   */
  match(p: EventProbe): EventMatch | undefined {
    const exact = this.find(p.title, p.startDate);
    if (exact && exact.source !== 'ai_collected') return { primary: exact, others: [] };
    const similar = [...this.all.values()].filter((e) => e !== exact && sameCollected(e, p));
    const candidates = exact ? [exact, ...similar] : similar.sort((a, b) => (b.updatedAt ?? '').localeCompare(a.updatedAt ?? ''));
    const [primary, ...others] = candidates;
    return primary ? { primary, others } : undefined;
  }

  /** そのサイトの AI 収集のイベント(重複として非公開にしたものを除く)。 */
  collectedBy(siteId: string): EventRecord[] {
    return [...this.all.values()].filter((e) => e.source === 'ai_collected' && e.sourceSiteId === siteId);
  }

  set(e: EventRecord): void {
    if (e.duplicateOf) {
      this.all.delete(e.eventId);
      for (const [k, v] of this.byKey) if (v.eventId === e.eventId) this.byKey.delete(k);
      return;
    }
    this.all.set(e.eventId, e);
    const start = jstDateOf(e.startDate);
    if (start) this.byKey.set(dedupeKey(e.title, start), e);
  }
}

export interface BuildArgs {
  site: SourceSite;
  valid: ValidEvent;
  sourceUrl: string;
  /** 本文か詳細ページで確かめた問い合わせ先の電話番号。 */
  contactPhone?: string | null;
  /** 詳細ページで電話を探した日時。 */
  detailCheckedAt?: string;
  coords: StoredCoords | null;
  /** 座標の取得を試みた日時(失敗でも入れる)。再利用したときは元の値。 */
  coordsTriedAt?: string;
  existing?: EventRecord;
  now: string;
}

/** 検証済みの1件から保存用イベントを作る。更新時は createdAt と既存の画像を引き継ぐ。 */
export function buildCollectedEvent({ site, valid, sourceUrl, contactPhone, detailCheckedAt, coords, coordsTriedAt, existing, now }: BuildArgs): EventRecord {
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
    ...(detailCheckedAt ? { detailCheckedAt } : {}),
    ...coordsFields(coords, now, coordsTriedAt),
    collectedAt: now,
    createdAt: existing?.createdAt ?? now,
    updatedAt: now,
  };
}

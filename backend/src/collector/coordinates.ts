import { MUNICIPALITY_NAMES } from '../core/constants.js';
import { eventSpan, todayJst } from '../core/dates.js';
import { coordsFields, GOOGLE_COORDS_REFRESH_DAYS, GOOGLE_COORDS_TTL_DAYS, googleCoordsAgeDays } from '../core/geo.js';
import { municipalityFromText } from '../core/personalization.js';
import type { Tables } from '../core/tables.js';
import type { EventRecord } from '../core/types.js';
import type { Geocoder } from '../ports/geocoder.js';

// 座標の保守(Google Geocoding の規約対応と、未取得イベントの補完)。収集の最後に1回実行する。
//
//  1. google 由来の座標が21日を過ぎた: まだ開催が終わっていないイベントは取り直す。
//  2. google 由来の座標が28日を過ぎた(取り直せなかった・終了した): 座標を消す。
//     規約上、Geocoding API の緯度経度は30日までしか保存できない。place_id は残してよい。
//  3. 座標が無い開催前のイベント: 取得を試みる。失敗も記録し、同じ場所を毎日試す(=課金)ことは避けて、7日たったら再試行する
//     (一時的な障害で失敗した場合や、場所の情報が後から充実した場合に拾うため)。
// 運営が指定した座標(manual)と国土地理院(gsi)の座標は触らない。

/** 座標を取得できなかった場所を再試行するまでの日数。 */
export const COORDS_RETRY_DAYS = 7;

export interface CoordinateSweepResult {
  refreshed: number;
  cleared: number;
  filled: number;
  /** Google への問い合わせを上限で打ち切ったために残した件数 */
  skipped: number;
}

/** 市町のヒント。保存済みの市町、場所・題名の文字列、収集元サイトの名前(例: 「宇和島市 イベントカレンダー」)の順に探す。 */
function hintOf(e: EventRecord, siteNames: Map<string, string>): { municipality: string } | undefined {
  const siteName = e.sourceSiteId ? siteNames.get(e.sourceSiteId) : undefined;
  const slug = e.municipality
    ?? municipalityFromText(`${e.title} ${e.locationName ?? ''}`)
    ?? (siteName ? municipalityFromText(siteName) : null)
    ?? undefined;
  const name = slug ? (MUNICIPALITY_NAMES as Record<string, string>)[slug] : undefined;
  return name ? { municipality: name } : undefined;
}

/** 期限を過ぎた google 座標を消した版。place_id と取得を試みた記録は残す。 */
function withoutCoords(e: EventRecord): EventRecord {
  const { coordsSource: _s, coordsAt: _a, ...rest } = e;
  return { ...rest, latitude: null, longitude: null };
}

export async function sweepCoordinates(
  tables: Tables,
  geocode: Geocoder,
  now: Date,
  opts: { maxLookups?: number } = {},
): Promise<CoordinateSweepResult> {
  const result: CoordinateSweepResult = { refreshed: 0, cleared: 0, filled: 0, skipped: 0 };
  const today = todayJst(now);
  const at = now.toISOString();
  let lookups = 0;
  const maxLookups = opts.maxLookups ?? 100;
  const siteNames = new Map((await tables.sourceSites.scan()).map((s) => [s.siteId, s.name] as const));

  for (const e of await tables.events.scan()) {
    const finished = (eventSpan(e.startDate, e.endDate)?.end ?? '9999') < today;
    const age = googleCoordsAgeDays(e, now);

    if (age !== null && age >= GOOGLE_COORDS_REFRESH_DAYS) {
      // 取り直せるのは、開催前または開催中で、場所の名前があるもの。
      if (!finished && e.locationName && lookups < maxLookups) {
        lookups++;
        const found = await geocode(e.locationName, hintOf(e, siteNames));
        if (found) {
          await tables.events.put({ ...e, latitude: found.lat, longitude: found.lng, ...coordsFields(found, at, at) });
          result.refreshed++;
          continue;
        }
      } else if (!finished && e.locationName) {
        result.skipped++;
      }
      if (age >= GOOGLE_COORDS_TTL_DAYS) {
        await tables.events.put(withoutCoords(e));
        result.cleared++;
      }
      continue;
    }

    const triedAgo = e.coordsTriedAt ? (now.getTime() - Date.parse(e.coordsTriedAt)) / 86_400_000 : Number.POSITIVE_INFINITY;
    const needsFill = e.latitude === null && e.longitude === null && triedAgo >= COORDS_RETRY_DAYS && e.locationName && !finished;
    if (needsFill) {
      if (lookups >= maxLookups) {
        result.skipped++;
        continue;
      }
      lookups++;
      const found = await geocode(e.locationName as string, hintOf(e, siteNames));
      if (found) {
        await tables.events.put({ ...e, latitude: found.lat, longitude: found.lng, ...coordsFields(found, at, at) });
        result.filled++;
      } else {
        await tables.events.put({ ...e, coordsTriedAt: at });
      }
    }
  }
  return result;
}

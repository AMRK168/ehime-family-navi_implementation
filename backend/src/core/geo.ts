import type { LatLng } from '../ports/geocoder.js';
import type { EventRecord } from './types.js';
import { badRequest } from './http.js';
import type { JsonObject } from './validation.js';

/** 愛媛県を囲む範囲。この外の座標は採用しない。 */
export const EHIME_BOUNDS = { minLat: 32.9, maxLat: 34.4, minLng: 132.0, maxLng: 133.7 };

export function inEhime(lat: number, lng: number): boolean {
  return lat >= EHIME_BOUNDS.minLat && lat <= EHIME_BOUNDS.maxLat && lng >= EHIME_BOUNDS.minLng && lng <= EHIME_BOUNDS.maxLng;
}

/**
 * ボディの任意の latitude / longitude を読む。どちらも無ければ null。
 * 片方だけ・数値でない・愛媛県の範囲外は 400。null は未指定として扱う。
 */
export function parseOptionalCoordinates(o: JsonObject): LatLng | null {
  const lat = o.latitude ?? undefined;
  const lng = o.longitude ?? undefined;
  if (lat === undefined && lng === undefined) return null;
  if (lat === undefined || lng === undefined) throw badRequest('latitude と longitude は両方指定してください');
  if (typeof lat !== 'number' || typeof lng !== 'number' || !Number.isFinite(lat) || !Number.isFinite(lng)) {
    throw badRequest('latitude と longitude は数値で指定してください');
  }
  if (!inEhime(lat, lng)) {
    const b = EHIME_BOUNDS;
    throw badRequest(`latitude は ${b.minLat}〜${b.maxLat}、longitude は ${b.minLng}〜${b.maxLng} (愛媛県内)で指定してください`);
  }
  return { lat, lng };
}

// ---------- Google Geocoding の座標の保存期間 ----------
// Google Maps Platform の規約: Geocoding API の緯度経度は最大30日間までキャッシュでき、その後は削除する。
// place_id は期限なく保存できる。そのため google 由来の座標は、取得から28日で更新または削除する。
// 運営が指定した座標(manual)と国土地理院(gsi)の座標は対象外。

/** google の座標を持てる日数(規約の30日に余裕を持たせた値)。 */
export const GOOGLE_COORDS_TTL_DAYS = 28;
/** この日数を過ぎたら、期限が来る前に取り直す。 */
export const GOOGLE_COORDS_REFRESH_DAYS = 21;

/** google 由来の座標を取得してからの日数。google 由来でない・日時が無ければ null。 */
export function googleCoordsAgeDays(e: Pick<EventRecord, 'coordsSource' | 'coordsAt'>, now: Date): number | null {
  if (e.coordsSource !== 'google') return null;
  const at = e.coordsAt ? Date.parse(e.coordsAt) : Number.NaN;
  // 取得日時が分からない google 座標は、期限切れとして扱う(安全側)。
  if (!Number.isFinite(at)) return Number.POSITIVE_INFINITY;
  return (now.getTime() - at) / 86_400_000;
}

/** 保存期間(28日)を過ぎた google 由来の座標か。 */
export function isGoogleCoordsExpired(e: Pick<EventRecord, 'coordsSource' | 'coordsAt'>, now: Date): boolean {
  const age = googleCoordsAgeDays(e, now);
  return age !== null && age >= GOOGLE_COORDS_TTL_DAYS;
}

/** 保存する座標。at は取得日時(再利用時は元の日時を引き継ぐ)。 */
export interface StoredCoords extends LatLng {
  at?: string;
}

/**
 * 座標とその出どころ・取得日時を、保存するイベントの項目にする。座標が無ければ空。
 * 出どころ(source)が無い座標は期限なしの扱いになるので、取得元は必ず source を付けること。
 */
export function coordsFields(coords: StoredCoords | null, now: string, triedAt?: string): Partial<EventRecord> {
  return {
    ...(coords && coords.source ? { coordsSource: coords.source, coordsAt: coords.at ?? now } : {}),
    ...(coords && coords.placeId ? { placeId: coords.placeId } : {}),
    ...(triedAt ? { coordsTriedAt: triedAt } : {}),
  };
}

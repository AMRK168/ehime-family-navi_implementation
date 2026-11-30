import { buildUserAgent } from '../collector/fetchPage.js';
import { createGeocoder, DEFAULT_MAX_GOOGLE_CALLS } from '../collector/geocode.js';
import type { Geocoder } from '../ports/geocoder.js';

/** GEOCODE_DISABLED が 1 / true なら外部通信せず常に null を返す(smoke・オフライン開発用)。 */
export function isGeocodeDisabled(env: NodeJS.ProcessEnv): boolean {
  return ['1', 'true'].includes((env.GEOCODE_DISABLED ?? '').trim().toLowerCase());
}

/**
 * ローカル / AWS 共通。Deps.geocoder と収集で使う座標の取得(collector/geocode.ts)。
 * GOOGLE_GEOCODING_API_KEY があれば Google Geocoding API を主に使い、無ければ国土地理院(住所の文字列のみ)。
 * GEOCODE_MAX_PER_RUN で Google への問い合わせ回数の上限を変えられる(既定100)。
 */
export function createGeocoderFromEnv(env: NodeJS.ProcessEnv, fetchImpl: typeof fetch = fetch): Geocoder {
  if (isGeocodeDisabled(env)) return async () => null;
  const max = Number.parseInt(env.GEOCODE_MAX_PER_RUN ?? '', 10);
  return createGeocoder(buildUserAgent(env.OPERATOR_EMAIL ?? ''), fetchImpl, {
    googleApiKey: env.GOOGLE_GEOCODING_API_KEY?.trim() || undefined,
    maxGoogleCalls: Number.isFinite(max) && max >= 0 ? max : DEFAULT_MAX_GOOGLE_CALLS,
  });
}
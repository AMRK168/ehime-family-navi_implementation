import { MUNICIPALITIES, MUNICIPALITY_NAMES } from '../core/constants.js';
import { inEhime } from '../core/geo.js';
import type { GeocodeHint, Geocoder, LatLng } from '../ports/geocoder.js';

export { inEhime };
export type { Geocoder, GeocodeHint, LatLng };

const GSI_ENDPOINT = 'https://msearch.gsi.go.jp/address-search/AddressSearch';
const GOOGLE_ENDPOINT = 'https://maps.googleapis.com/maps/api/geocode/json';
const GEOCODE_TIMEOUT_MS = 10_000;
/** 1つの geocoder(=1回の収集)で Google に問い合わせる回数の上限。課金の暴走を防ぐ。 */
export const DEFAULT_MAX_GOOGLE_CALLS = 100;

// ---------- Google Geocoding API(施設名にも対応。主な経路) ----------

/** 施設・公園・自然物など、地図上の1点を指すタイプ。 */
const PLACE_TYPES = ['establishment', 'point_of_interest', 'park', 'natural_feature', 'airport', 'transit_station'];
/** 番地レベルの住所を指すタイプ。 */
const ADDRESS_TYPES = ['premise', 'subpremise', 'street_address'];

interface GoogleResult {
  types?: string[];
  formatted_address?: string;
  place_id?: string;
  partial_match?: boolean;
  geometry?: { location?: { lat?: number; lng?: number }; location_type?: string };
}

/**
 * Google の応答から、**地図上の1点として使える**最上位の結果だけを座標にする。
 * 県・市町村など広い範囲(locality / administrative_area)を返した場合は null。
 * 実測: 存在しない施設名は「愛媛県」(administrative_area_level_1, APPROXIMATE)を返す。
 * それを施設の位置にしないための判定が中心。
 */
export function pickGoogleCoordinate(json: unknown): LatLng | null {
  const j = json as { status?: string; results?: GoogleResult[] } | null;
  if (j?.status !== 'OK' || !Array.isArray(j.results)) return null;
  const r = j.results[0]; // Google の順位づけを信頼し、先頭だけを見る(下位の同名施設を拾わない)
  if (!r) return null;
  const types = r.types ?? [];
  const isPlace = types.some((t) => PLACE_TYPES.includes(t));
  const isAddress = types.some((t) => ADDRESS_TYPES.includes(t)) && r.geometry?.location_type !== 'APPROXIMATE';
  if (!isPlace && !isAddress) return null;
  if (r.partial_match && !isPlace) return null; // 一部しか一致しない住所は別の場所の可能性が高い
  const lat = r.geometry?.location?.lat;
  const lng = r.geometry?.location?.lng;
  if (typeof lat !== 'number' || typeof lng !== 'number' || !inEhime(lat, lng)) return null;
  if (!(r.formatted_address ?? '').includes('愛媛県')) return null;
  return { lat, lng, source: 'google', ...(r.place_id ? { placeId: r.place_id } : {}) };
}

/** Google が使えない状態(キー無効・上限・一時障害)。呼び出し側は国土地理院にフォールバックする。 */
class GoogleUnavailable extends Error {
  constructor(
    readonly status: string,
    message: string,
    /** 以後この geocoder では Google を使わない(キー無効・日次上限など)。 */
    readonly permanent: boolean,
  ) {
    super(message);
  }
}

/** キーがログに出ないよう、メッセージ中のAPIキーらしい文字列を伏せる。 */
function redact(s: string): string {
  return s.replace(/AIza[0-9A-Za-z_-]{20,}/g, 'AIza***');
}

async function geocodeWithGoogle(apiKey: string, name: string, hint: GeocodeHint | undefined, fetchImpl: typeof fetch): Promise<LatLng | null> {
  const municipality = hint?.municipality;
  const address = municipality && !name.includes(municipality) ? `${municipality}${name}` : name;
  const url = new URL(GOOGLE_ENDPOINT);
  url.search = new URLSearchParams({
    address,
    components: 'country:JP|administrative_area:愛媛県',
    region: 'jp',
    language: 'ja',
    key: apiKey,
  }).toString();
  let res: Response;
  try {
    res = await fetchImpl(url, { signal: AbortSignal.timeout(GEOCODE_TIMEOUT_MS) });
  } catch (err) {
    throw new GoogleUnavailable('NETWORK', redact(err instanceof Error ? err.message : String(err)), false);
  }
  if (!res.ok) throw new GoogleUnavailable(`HTTP ${res.status}`, `HTTP ${res.status}`, res.status === 403);
  const body = (await res.json()) as { status?: string; error_message?: string };
  switch (body.status) {
    case 'OK':
    case 'ZERO_RESULTS':
      return pickGoogleCoordinate(body);
    case 'REQUEST_DENIED':
    case 'OVER_DAILY_LIMIT':
    case 'OVER_QUERY_LIMIT':
    case 'INVALID_REQUEST':
      throw new GoogleUnavailable(body.status, redact(body.error_message ?? body.status), true);
    default:
      throw new GoogleUnavailable(body.status ?? 'UNKNOWN', redact(body.error_message ?? 'UNKNOWN'), false);
  }
}

// ---------- 国土地理院の住所検索(キー不要。住所の文字列にだけ有効) ----------

/** 全角半角・空白を揃え、先頭の「愛媛県」を除く。 */
function normalizeAddress(s: string): string {
  return s.normalize('NFKC').replace(/\s+/g, '').replace(/^愛媛県/, '');
}

/** 市町村より細かい住所か(例: 「松山市丸之内」は true、「松山市」「愛媛県」は false)。 */
function isFinerThanMunicipality(address: string): boolean {
  return /^[^市町村]+[市町村].+/.test(address);
}

/**
 * 国土地理院の結果(GeoJSON Feature の配列)から、**場所の文字列に実際に含まれる住所**に一致した、
 * 愛媛県内の座標だけを選ぶ。
 *
 * 国土地理院の住所検索は施設名を知らない。未知の名前(「坂の上の雲ミュージアム」「広瀬歴史記念館」など)は
 * 「愛媛県」だけに一致して県庁の座標を返し、「松山城」は「愛媛県松山市」の中心を返す。
 * これをそのまま使うと別の場所にピンが立つので、次の2つを満たす結果だけ採用する(2026-11-11 に実測して判明)。
 *  1. 一致した住所が市町村より細かい(町名・丁目まで)
 *  2. その住所が場所の文字列に含まれている(あいまい一致で別の町名に流れた結果を除く)
 * 採用できなければ null(座標なし。地図検索には出ないが、一覧には出る)。
 */
export function pickMatchingCoordinate(results: unknown, locationName: string): LatLng | null {
  if (!Array.isArray(results)) return null;
  const name = normalizeAddress(locationName);
  for (const r of results) {
    const f = r as { geometry?: { coordinates?: unknown }; properties?: { title?: unknown } } | null;
    const coords = f?.geometry?.coordinates;
    const title = typeof f?.properties?.title === 'string' ? normalizeAddress(f.properties.title) : '';
    if (!Array.isArray(coords) || coords.length < 2 || title === '') continue;
    if (!isFinerThanMunicipality(title) || !name.includes(title)) continue;
    const [lng, lat] = coords;
    if (typeof lat === 'number' && typeof lng === 'number' && inEhime(lat, lng)) return { lat, lng, source: 'gsi' };
  }
  return null;
}

async function geocodeWithGsi(userAgent: string, name: string, fetchImpl: typeof fetch): Promise<LatLng | null> {
  try {
    const res = await fetchImpl(`${GSI_ENDPOINT}?q=${encodeURIComponent(`愛媛県${name}`)}`, {
      headers: { 'User-Agent': userAgent },
      signal: AbortSignal.timeout(GEOCODE_TIMEOUT_MS),
    });
    return res.ok ? pickMatchingCoordinate(await res.json(), name) : null;
  } catch {
    return null;
  }
}

// ---------- 場所名の整形 ----------

const MUNICIPALITY_SUFFIX_NAMES = MUNICIPALITIES.map((s) => MUNICIPALITY_NAMES[s]);

/**
 * イベントの場所の書き方(「道後温泉本館周辺(松山市)」「イオンモール今治新都市ほか6会場」)を、
 * 施設名だけの検索語に整える。装飾が付いたままだと Google は一部一致で別の場所を返す
 * (実測: 「道後温泉本館周辺(松山市)」→ 8km離れた北吉田町、「松山市道後温泉本館」→ 正しい位置)。
 *  - 括弧の中身は捨てるが、市町名ならヒントとして返す
 *  - 「・」「、」で複数の場所が並ぶときは最初の1つ
 *  - 末尾の「ほか…」「周辺」「付近」「一帯」「前特別会場」「前発着」「N階…」を除く
 * 整形の結果が空になるときは元の文字列を使う。
 */
export function normalizeLocationQuery(raw: string): { query: string; municipality?: string } {
  let s = raw.normalize('NFKC').trim();
  let municipality: string | undefined;
  for (const m of s.matchAll(/[(（『「【［[]([^)）』」】］\]]*)[)）』」】］\]]/g)) {
    const name = MUNICIPALITY_SUFFIX_NAMES.find((n) => (m[1] ?? '').includes(n));
    if (name) municipality = name;
  }
  s = s.replace(/[(（『「【［[][^)）』」】］\]]*[)）』」】］\]]/g, ' ');
  s = (s.split(/[・、,，/／]/)[0] ?? s).trim();
  for (let i = 0; i < 3; i++) {
    const before = s;
    s = s
      .replace(/(ほか|他|等|など).*$/, '')
      .replace(/(前)?(特別会場|発着)$/, '')
      .replace(/(周辺|付近|一帯)$/, '')
      .replace(/(地下)?\d+階.*$/, '')
      .trim();
    if (s === before) break;
  }
  return { query: s === '' ? raw.normalize('NFKC').trim() : s, ...(municipality ? { municipality } : {}) };
}
// ---------- 合成 ----------

export interface GeocoderOptions {
  /** Google Geocoding API のキー。無ければ国土地理院(住所の文字列のみ)だけを使う。 */
  googleApiKey?: string;
  /** Google への問い合わせ回数の上限(既定 DEFAULT_MAX_GOOGLE_CALLS)。超えたら国土地理院のみ。 */
  maxGoogleCalls?: number;
  warn?: (message: string) => void;
}

/**
 * 場所の名前から座標を引く。
 *  1. Google キーがあれば Google Geocoding(施設名OK)。見つからない・粗すぎる場合は null(国土地理院には回さない)。
 *  2. Google が使えない(キー無し・無効・上限・障害)ときは国土地理院の住所検索(住所の文字列のみ有効)。
 * 同じ(市町名, 場所)は1回だけ問い合わせ、結果(null含む)をこの geocoder の生存期間中キャッシュする。
 */
export function createGeocoder(userAgent: string, fetchImpl: typeof fetch = fetch, opts: GeocoderOptions = {}): Geocoder {
  const cache = new Map<string, LatLng | null>();
  const warn = opts.warn ?? ((m: string) => console.warn(m));
  const maxCalls = opts.maxGoogleCalls ?? DEFAULT_MAX_GOOGLE_CALLS;
  let googleCalls = 0;
  let googleDisabled = !opts.googleApiKey;
  let warnedLimit = false;

  return async (locationName, hint) => {
    const name = locationName.trim();
    if (name === '') return null;
    // Google には整形した施設名で問い合わせる(装飾が付いたままだと別の場所に一致する)。
    // 市町名は、場所の括弧内にあればそれを、無ければ呼び出し側のヒントを使う。
    const normalized = normalizeLocationQuery(name);
    const municipality = normalized.municipality ?? hint?.municipality;
    const googleHint: GeocodeHint | undefined = municipality ? { municipality } : undefined;
    const key = `${municipality ?? ''}|${normalized.query}`;
    if (cache.has(key)) return cache.get(key) ?? null;

    let result: LatLng | null = null;
    let answered = false;
    if (!googleDisabled && opts.googleApiKey) {
      if (googleCalls >= maxCalls) {
        if (!warnedLimit) warn(`[geocode] Google への問い合わせが上限(${maxCalls}回)に達しました。以降は国土地理院のみ使います`);
        warnedLimit = true;
      } else {
        googleCalls++;
        try {
          result = await geocodeWithGoogle(opts.googleApiKey, normalized.query, googleHint, fetchImpl);
          answered = true;
        } catch (err) {
          const e = err instanceof GoogleUnavailable ? err : new GoogleUnavailable('UNKNOWN', redact(String(err)), false);
          if (e.permanent) {
            googleDisabled = true;
            warn(`[geocode] Google Geocoding を使えません (${e.status}): ${e.message}。以降は国土地理院のみ使います`);
          }
        }
      }
    }
    if (!answered) result = await geocodeWithGsi(userAgent, name, fetchImpl);

    cache.set(key, result);
    return result;
  };
}

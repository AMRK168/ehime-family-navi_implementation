// すでに保存されているイベントに座標を付ける/保守する(座標が無い開催前のイベントの補完、Google 座標の更新・期限切れの削除)。
// 収集の最後にも同じ処理が毎回走るので、通常は不要。Google のキーを設定した直後などに1回実行する。
//
//   npm run backfill-coordinates                 ローカルの .local-data に対して実行
//   オプション: --max <回数>  Google への問い合わせ上限(既定 100)
import { resolve } from 'node:path';
import { createGeocoderFromEnv } from '../src/adapters/geocoderFromEnv.js';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { sweepCoordinates } from '../src/collector/coordinates.js';

const i = process.argv.indexOf('--max');
const parsed = i >= 0 ? Number.parseInt(process.argv[i + 1] ?? '', 10) : 100;
const max = Number.isFinite(parsed) && parsed >= 0 ? parsed : 100;
const env: NodeJS.ProcessEnv = { ...process.env, GEOCODE_MAX_PER_RUN: String(max) };

if (!env.GOOGLE_GEOCODING_API_KEY) {
  console.warn('GOOGLE_GEOCODING_API_KEY が未設定です。国土地理院(住所の文字列のみ)で試します。');
}
const tables = createLocalTables(resolve(env.LOCAL_DATA_DIR || '.local-data'));
const result = await sweepCoordinates(tables, createGeocoderFromEnv(env), new Date(), { maxLookups: max });
console.log(`座標の保守: 補完=${result.filled} 取り直し=${result.refreshed} 期限切れで削除=${result.cleared} 上限で見送り=${result.skipped}`);

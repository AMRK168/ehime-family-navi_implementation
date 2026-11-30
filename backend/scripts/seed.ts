// 動作確認用のサンプルデータを .local-data に投入する(何度実行しても同じIDで上書きされる)。
// すべて架空のイベント。実在サイトのイベントではない。出典URLは example.com(予約済みドメイン)。
import { resolve } from 'node:path';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { addDays, todayJst } from '../src/core/dates.js';
import type { EventRecord, SourceSite } from '../src/core/types.js';

const today = todayJst();
const nowIso = new Date().toISOString();

interface Sample {
  n: number;
  title: string;
  place: string | null;
  lat: number | null;
  lng: number | null;
  startOffset: number | null;
  days: number;
  category: string;
  source: EventRecord['source'];
  description: string | null;
  contactPhone?: string;
}

const NOTE = '※サンプルデータです(架空のイベント)。';

const SAMPLES: Sample[] = [
  { n: 1, title: '【サンプル】松山城 親子ものづくり体験', place: '松山城(松山市)', lat: 33.8456, lng: 132.7657, startOffset: 3, days: 0, category: 'experience', source: 'user_submitted', description: `親子で楽しむ工作教室のサンプルです。${NOTE}`, contactPhone: '089-000-0000' },
  { n: 2, title: '【サンプル】道後 ひなたマルシェ', place: '道後温泉本館周辺(松山市)', lat: 33.8518, lng: 132.7867, startOffset: 7, days: 1, category: 'market', source: 'ai_collected', description: `地元の食材と雑貨のマーケットのサンプルです。${NOTE}` },
  { n: 3, title: '【サンプル】今治城 夏のこども音楽会', place: '今治城(今治市)', lat: 34.0658, lng: 133.0036, startOffset: 10, days: 0, category: 'performance', source: 'ai_collected', description: null },
  { n: 4, title: '【サンプル】大洲城 かんさつ会', place: '大洲城(大洲市)', lat: 33.5062, lng: 132.5456, startOffset: -2, days: 7, category: 'exhibition', source: 'ai_collected', description: `開催中の展示のサンプルです。${NOTE}` },
  { n: 5, title: '【サンプル】砥部 やきものワークショップ', place: '砥部町(砥部焼のまち)', lat: 33.743, lng: 132.79, startOffset: 20, days: 1, category: 'workshop', source: 'user_submitted', description: `器づくりを体験するサンプルです。${NOTE}` },
  { n: 6, title: '【サンプル】宇和島 海のごちそうフェア', place: '宇和島市中心部', lat: 33.222, lng: 132.5648, startOffset: 14, days: 1, category: 'food', source: 'ai_collected', description: `海の幸を味わうサンプルイベントです。${NOTE}` },
  { n: 7, title: '【サンプル】愛南 星空観察会', place: null, lat: null, lng: null, startOffset: 5, days: 0, category: 'nature', source: 'ai_collected', description: null },
  { n: 8, title: '【サンプル】新居浜 太鼓まつり前夜祭', place: '新居浜市中心部', lat: 33.96, lng: 133.283, startOffset: -20, days: 1, category: 'festival', source: 'ai_collected', description: `すでに終了したサンプルです。${NOTE}` },
  { n: 9, title: '【サンプル】西条 水と遊ぶ広場', place: '西条市中心部', lat: 33.9183, lng: 133.1822, startOffset: -10, days: 0, category: 'sports', source: 'user_submitted', description: `すでに終了したサンプルです。${NOTE}` },
  { n: 10, title: '【サンプル】内子 町並みさんぽ', place: '内子町中心部', lat: 33.5359, lng: 132.658, startOffset: 30, days: 0, category: 'festival', source: 'ai_collected', description: `古い町並みを歩くサンプルです。${NOTE}` },
  { n: 11, title: '【サンプル】四国中央 こども凧あげ大会', place: '四国中央市川之江', lat: 33.984, lng: 133.57, startOffset: 12, days: 0, category: 'sports', source: 'ai_collected', description: `凧あげのサンプルイベントです。${NOTE}` },
  { n: 12, title: '【サンプル】八幡浜 みなと朝市', place: null, lat: null, lng: null, startOffset: null, days: 0, category: 'market', source: 'ai_collected', description: null },
];

function toEvent(s: Sample): EventRecord {
  const start = s.startOffset === null ? null : addDays(today, s.startOffset);
  const end = start === null ? null : addDays(start, s.days);
  const missing = [
    ...(start === null ? ['startDate'] : []),
    ...(s.place === null ? ['locationName'] : []),
    ...(s.description === null ? ['description'] : []),
  ];
  const aiCollected = s.source === 'ai_collected';
  return {
    eventId: `evt_sample${String(s.n).padStart(2, '0')}`,
    title: s.title,
    description: s.description,
    locationName: s.place,
    latitude: s.lat,
    longitude: s.lng,
    startDate: start,
    endDate: end,
    category: s.category,
    imageKey: null,
    imageUrl: null,
    source: s.source,
    sourceSiteId: aiCollected ? 'site_sample' : null,
    sourceUrl: aiCollected ? `https://example.com/sample-events/${s.n}` : null,
    displayDeadline: end,
    completeness: missing.length === 0 ? 'full' : 'partial',
    missingFields: missing,
    ...(aiCollected ? { collectedAt: nowIso } : { submissionStatus: 'published' as const }),
    ...(s.contactPhone ? { contactPhone: s.contactPhone } : {}),
    createdAt: addDays(today, -s.n) + 'T00:00:00.000Z',
  };
}

const sampleSite: SourceSite = {
  siteId: 'site_sample',
  name: '【サンプル】収集元サイト(無効・実在しません)',
  url: 'https://example.com/sample-events/feed.ics',
  fetchType: 'feed',
  permissionType: 'public',
  permissionNote: 'サンプル。実在サイトではなく、収集は無効にしています。',
  enabled: false,
  lastCollectedAt: null,
  lastResult: null,
  lastContentHash: null,
  createdAt: nowIso,
};

const tables = createLocalTables(resolve(process.env.LOCAL_DATA_DIR || '.local-data'));
for (const s of SAMPLES) await tables.events.put(toEvent(s));
await tables.sourceSites.put(sampleSite);
console.log(`サンプルイベント ${SAMPLES.length} 件と収集元サイト 1 件(enabled=false)を投入しました。`);

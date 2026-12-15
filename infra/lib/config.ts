import { existsSync } from 'node:fs';
import * as path from 'node:path';
import { RemovalPolicy, type App } from 'aws-cdk-lib';

/** デプロイ時に外から受け取る値と、固定の設計値をまとめたもの。 */
export interface DeployConfig {
  adminApiKey: string;
  geminiApiKey: string;
  geminiModel: string;
  /** 1日(JST)に許す Gemini 呼び出し回数。無料枠(1日20回/モデル)に余裕を残した既定。課金を有効にしたら上げる。 */
  geminiDailyBudget: number;
  /** Gemini 呼び出しの最小間隔(ミリ秒) */
  geminiMinIntervalMs: number;
  /** Google Geocoding API のキー(サーバー用、任意)。無ければ国土地理院の住所検索だけで座標を探す。 */
  googleGeocodingApiKey?: string;
  /** 1回の実行(収集・承認)で Google に問い合わせる回数の上限(課金の暴走防止) */
  geocodeMaxPerRun: number;
  /** 利用者の掲載の掲載期間(承認日からの日数) */
  listingMaxDays: number;
  /**
   * ブラウザ用の Google Maps JavaScript API キー(任意)。配信する config.js に入る。
   * ページを開いた人には見えるため、Google Cloud 側でウェブサイトの制限と API の制限を掛ける前提。未指定なら地図は案内文。
   */
  mapsApiKey?: string;
  operatorEmail: string;
  senderEmail: string;
  tablePrefix: string;
  removalPolicy: RemovalPolicy;
  budgetUsd: number;
}

/** 既定のリージョン(東京。backend_spec_v2 の前提)。 */
export const DEFAULT_REGION = 'ap-northeast-1';

/**
 * デプロイ先のリージョン。`-c region=...` → 環境変数 DEPLOY_REGION → プロファイルのリージョン(CDK_DEFAULT_REGION)→ 東京 の順。
 * 新しい登録方式の AWS アカウントは住所の国でリージョンが1つに決まる(日本は ap-southeast-2)ため、指定できるようにしている。
 */
export function resolveRegion(app: App): string {
  const region = pick(app, 'region', 'DEPLOY_REGION') ?? process.env.CDK_DEFAULT_REGION ?? DEFAULT_REGION;
  if (!/^[a-z]{2}(-[a-z]+)+-\d$/.test(region)) throw new Error(`region の形式が不正です(指定値: ${region})`);
  return region;
}
/** HTTP API のステージ名。backend の STAGE_PREFIX と同じ値を渡す。 */
export const STAGE_NAME = 'prod';
/** requirements.md D7 の既定(backend の DEFAULT_GEMINI_MODEL と同じ)。gemini-3.5-flash は応答が遅くタイムアウトしたため変更した。 */
export const DEFAULT_GEMINI_MODEL = 'gemini-3.5-flash-lite';
const DEFAULT_GEMINI_DAILY_BUDGET = 18;
const DEFAULT_GEMINI_MIN_INTERVAL_MS = 3000;
const DEFAULT_GEOCODE_MAX_PER_RUN = 100;
/** 利用者の掲載の掲載期間(承認日からの日数)。実証実験の間は3か月(backend の DEFAULT_LISTING_MAX_DAYS と同じ)。 */
const DEFAULT_LISTING_MAX_DAYS = 90;
const DEFAULT_TABLE_PREFIX = 'ehime-navi-v2-';
const DEFAULT_BUDGET_USD = 10;
const MIN_ADMIN_KEY_LENGTH = 16;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/** CDK context (-c name=value) を優先し、無ければ環境変数から読む。空文字は未指定として扱う。 */
function pick(app: App, contextName: string, envName: string): string | undefined {
  const fromContext = app.node.tryGetContext(contextName) as unknown;
  if (typeof fromContext === 'string' && fromContext.trim() !== '') return fromContext.trim();
  const fromEnv = process.env[envName];
  return fromEnv && fromEnv.trim() !== '' ? fromEnv.trim() : undefined;
}

const REQUIRED = [
  { context: 'adminApiKey', env: 'ADMIN_API_KEY', label: '運営用APIキー(X-Admin-Key)' },
  { context: 'geminiApiKey', env: 'GEMINI_API_KEY', label: 'Gemini APIキー' },
  { context: 'operatorEmail', env: 'OPERATOR_EMAIL', label: '運営の通知先メールアドレス' },
  { context: 'senderEmail', env: 'SENDER_EMAIL', label: 'SES 送信元メールアドレス' },
] as const;

function nonNegativeInt(app: App, contextName: string, envName: string, fallback: number): number {
  const raw = pick(app, contextName, envName);
  if (raw === undefined) return fallback;
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 0) throw new Error(`${contextName} は 0 以上の整数にしてください(指定値: ${raw})`);
  return n;
}

function parseRemovalPolicy(raw: string | undefined): RemovalPolicy {
  // 実験データ(行動ログ・予約・申請)は消えると取り戻せないため、既定は RETAIN。
  // cdk destroy 後にデータごと消したい場合だけ -c removalPolicy=destroy を明示する。
  if (raw === undefined || raw === 'retain') return RemovalPolicy.RETAIN;
  if (raw === 'destroy') return RemovalPolicy.DESTROY;
  throw new Error(`removalPolicy は retain か destroy を指定してください(指定値: ${raw})`);
}

export function loadDeployConfig(app: App): DeployConfig {
  const values = new Map<string, string>();
  const missing: string[] = [];
  for (const r of REQUIRED) {
    const v = pick(app, r.context, r.env);
    if (v === undefined) missing.push(`  - ${r.label}: -c ${r.context}=<値> または 環境変数 ${r.env}`);
    else values.set(r.context, v);
  }
  if (missing.length > 0) {
    throw new Error(
      `必須の値が指定されていません。\n${missing.join('\n')}\n` +
      '秘密値はコードに書かず、デプロイ時に渡してください(手順は infra/README.md)。',
    );
  }

  const adminApiKey = values.get('adminApiKey') as string;
  if (adminApiKey.length < MIN_ADMIN_KEY_LENGTH) {
    throw new Error(`adminApiKey は ${MIN_ADMIN_KEY_LENGTH} 文字以上にしてください(総当たり対策)`);
  }
  for (const key of ['operatorEmail', 'senderEmail'] as const) {
    if (!EMAIL_RE.test(values.get(key) as string)) throw new Error(`${key} がメールアドレスの形式ではありません`);
  }

  const budgetRaw = pick(app, 'budgetUsd', 'BUDGET_USD');
  const budgetUsd = budgetRaw === undefined ? DEFAULT_BUDGET_USD : Number(budgetRaw);
  if (!Number.isFinite(budgetUsd) || budgetUsd <= 0) throw new Error('budgetUsd は 0 より大きい数値にしてください');

  const geminiDailyBudget = nonNegativeInt(app, 'geminiDailyBudget', 'GEMINI_DAILY_BUDGET', DEFAULT_GEMINI_DAILY_BUDGET);
  const geminiMinIntervalMs = nonNegativeInt(app, 'geminiMinIntervalMs', 'GEMINI_MIN_INTERVAL_MS', DEFAULT_GEMINI_MIN_INTERVAL_MS);

  const geocodeMaxPerRun = nonNegativeInt(app, 'geocodeMaxPerRun', 'GEOCODE_MAX_PER_RUN', DEFAULT_GEOCODE_MAX_PER_RUN);
  const listingMaxDays = nonNegativeInt(app, 'listingMaxDays', 'LISTING_MAX_DAYS', DEFAULT_LISTING_MAX_DAYS);
  if (listingMaxDays < 1) throw new Error('listingMaxDays は 1 以上にしてください');
  const googleGeocodingApiKey = pick(app, 'googleGeocodingApiKey', 'GOOGLE_GEOCODING_API_KEY');
  const mapsApiKey = pick(app, 'mapsApiKey', 'MAPS_API_KEY');
  if (mapsApiKey !== undefined && !/^[A-Za-z0-9_-]+$/.test(mapsApiKey)) {
    throw new Error('mapsApiKey は英数字・-・_ のみのキーを指定してください');
  }
  if (mapsApiKey !== undefined && mapsApiKey === googleGeocodingApiKey) {
    // ブラウザに出るキーでサーバー用の Geocoding まで使えると、誰でも課金付きで呼べてしまう。
    throw new Error('mapsApiKey(ブラウザ用)と googleGeocodingApiKey(サーバー用)は別のキーにしてください');
  }

  return {
    adminApiKey,
    geminiApiKey: values.get('geminiApiKey') as string,
    geminiModel: pick(app, 'geminiModel', 'GEMINI_MODEL') ?? DEFAULT_GEMINI_MODEL,
    geminiDailyBudget,
    geminiMinIntervalMs,
    ...(googleGeocodingApiKey ? { googleGeocodingApiKey } : {}),
    geocodeMaxPerRun,
    listingMaxDays,
    ...(mapsApiKey ? { mapsApiKey } : {}),
    operatorEmail: values.get('operatorEmail') as string,
    senderEmail: values.get('senderEmail') as string,
    tablePrefix: pick(app, 'tablePrefix', 'TABLE_PREFIX') ?? DEFAULT_TABLE_PREFIX,
    removalPolicy: parseRemovalPolicy(pick(app, 'removalPolicy', 'REMOVAL_POLICY')),
    budgetUsd,
  };
}

/** backend の `npm run bundle` の出力先。 */
export const BACKEND_DIST_DIR = path.resolve(__dirname, '..', '..', 'backend', 'dist');

/** dist が無いまま synth すると CDK の素っ気ないエラーになるので、先に原因と対処を伝える。 */
export function assertBackendBundled(): void {
  const missing = ['api.js', 'collect.js'].filter((f) => !existsSync(path.join(BACKEND_DIST_DIR, f)));
  if (missing.length > 0) {
    throw new Error(
      `backend のバンドルが見つかりません: ${missing.map((f) => path.join(BACKEND_DIST_DIR, f)).join(', ')}\n` +
      '先に infra で `npm run build:backend` を実行してください(backend の node_modules が無ければ backend で npm install)。',
    );
  }
}

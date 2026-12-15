export interface AppConfig {
  /** 空なら管理APIは全拒否。 */
  adminApiKey: string;
  operatorEmail: string;
  senderEmail: string;
  /** imageUrl = assetBaseUrl + "/" + imageKey。空の場合はローカルサーバーがリクエスト元オリジンから組み立てる。 */
  assetBaseUrl: string;
  stagePrefix: string;
  /** ブラウザ版アプリの公開URL(末尾スラッシュなし)。共有リンクのページで、アプリへの転送先と og:url / og:image に使う。空なら相対URL。 */
  webAppUrl: string;
  /** 利用者の掲載の掲載期間(承認日からの日数)。実証実験の間は90日(business_listing_spec_v2.md 7章)。 */
  listingMaxDays: number;
}

/** 掲載期間の既定(3か月)。 */
export const DEFAULT_LISTING_MAX_DAYS = 90;

function positiveInt(raw: string | undefined, fallback: number): number {
  const n = Number.parseInt(raw ?? '', 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

export function loadConfig(env: NodeJS.ProcessEnv): AppConfig {
  return {
    adminApiKey: env.ADMIN_API_KEY ?? '',
    operatorEmail: env.OPERATOR_EMAIL ?? '',
    senderEmail: env.SENDER_EMAIL ?? '',
    assetBaseUrl: (env.ASSET_BASE_URL ?? '').replace(/\/+$/, ''),
    stagePrefix: (env.STAGE_PREFIX ?? '').replace(/^\/+|\/+$/g, ''),
    webAppUrl: (env.WEB_APP_URL ?? '').replace(/\/+$/, ''),
    listingMaxDays: positiveInt(env.LISTING_MAX_DAYS, DEFAULT_LISTING_MAX_DAYS),
  };
}

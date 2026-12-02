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
}

export function loadConfig(env: NodeJS.ProcessEnv): AppConfig {
  return {
    adminApiKey: env.ADMIN_API_KEY ?? '',
    operatorEmail: env.OPERATOR_EMAIL ?? '',
    senderEmail: env.SENDER_EMAIL ?? '',
    assetBaseUrl: (env.ASSET_BASE_URL ?? '').replace(/\/+$/, ''),
    stagePrefix: (env.STAGE_PREFIX ?? '').replace(/^\/+|\/+$/g, ''),
    webAppUrl: (env.WEB_APP_URL ?? '').replace(/\/+$/, ''),
  };
}

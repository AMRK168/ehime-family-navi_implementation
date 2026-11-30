export interface AppConfig {
  /** 空なら管理APIは全拒否。 */
  adminApiKey: string;
  operatorEmail: string;
  senderEmail: string;
  /** imageUrl = assetBaseUrl + "/" + imageKey。空の場合はローカルサーバーがリクエスト元オリジンから組み立てる。 */
  assetBaseUrl: string;
  stagePrefix: string;
}

export function loadConfig(env: NodeJS.ProcessEnv): AppConfig {
  return {
    adminApiKey: env.ADMIN_API_KEY ?? '',
    operatorEmail: env.OPERATOR_EMAIL ?? '',
    senderEmail: env.SENDER_EMAIL ?? '',
    assetBaseUrl: (env.ASSET_BASE_URL ?? '').replace(/\/+$/, ''),
    stagePrefix: (env.STAGE_PREFIX ?? '').replace(/^\/+|\/+$/g, ''),
  };
}

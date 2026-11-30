import type { AuthProvider } from '../ports/auth.js';
import type { Geocoder } from '../ports/geocoder.js';
import type { Mailer } from '../ports/mailer.js';
import type { StoragePort } from '../ports/storage.js';
import type { AppConfig } from './config.js';
import type { ApiRequest } from './http.js';
import type { Tables } from './tables.js';

/** 業務ロジックが依存するものすべて。ローカルとAWSで中身だけが違う。 */
export interface Deps {
  tables: Tables;
  auth: AuthProvider;
  storage: StoragePort;
  mailer: Mailer;
  /** 運営承認時の座標補完に使う。外部通信はアダプタ側が担い、コアは呼ぶだけ。 */
  geocoder: Geocoder;
  config: AppConfig;
}

export interface Ctx {
  req: ApiRequest;
  deps: Deps;
  params: Record<string, string>;
  query: Record<string, string>;
  /** JSON を解釈した結果。ボディが空なら undefined。 */
  body: unknown;
  userId?: string;
}

export type AuthedCtx = Ctx & { userId: string };

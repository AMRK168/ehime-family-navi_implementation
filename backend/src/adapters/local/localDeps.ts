import { resolve } from 'node:path';
import { loadConfig } from '../../core/config.js';
import type { Deps } from '../../core/context.js';
import { createGeocoderFromEnv } from '../geocoderFromEnv.js';
import { ConsoleMailer } from './consoleMailer.js';
import { createLocalTables } from './fileTable.js';
import { loadTokenSecret, LocalAuth } from './localAuth.js';
import { LocalStorage } from './localStorage.js';

export interface LocalRuntime {
  deps: Deps;
  auth: LocalAuth;
  storage: LocalStorage;
  dataDir: string;
  port: number;
}

/** ローカル開発用の依存一式。データは LOCAL_DATA_DIR(既定 .local-data)に置く。 */
export async function createLocalRuntime(env: NodeJS.ProcessEnv = process.env): Promise<LocalRuntime> {
  const dataDir = resolve(env.LOCAL_DATA_DIR || '.local-data');
  const port = Number(env.PORT || 3000);
  const auth = new LocalAuth(await loadTokenSecret(dataDir, env.LOCAL_TOKEN_SECRET || undefined));
  const storage = new LocalStorage(resolve(dataDir), `http://localhost:${port}`);
  const deps: Deps = {
    tables: createLocalTables(dataDir),
    auth,
    storage,
    mailer: new ConsoleMailer(),
    geocoder: createGeocoderFromEnv(env),
    config: loadConfig(env),
  };
  return { deps, auth, storage, dataDir, port };
}

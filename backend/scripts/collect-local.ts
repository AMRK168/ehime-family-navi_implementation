// ローカルの .local-data に対して収集を1回実行する。GEMINI_API_KEY が必要(iCalのみのサイトなら不要)。
import { resolve } from 'node:path';
import { createLocalTables } from '../src/adapters/local/fileTable.js';
import { runCollection } from '../src/collector/collect.js';
import { createServices } from '../src/collector/services.js';

const dataDir = resolve(process.env.LOCAL_DATA_DIR || '.local-data');
if (!process.env.GEMINI_API_KEY) {
  console.warn('GEMINI_API_KEY が未設定です。html / RSS / Atom のサイトは失敗として記録されます(iCalは処理できます)。');
}

const run = await runCollection(createLocalTables(dataDir), createServices(process.env));
console.log(JSON.stringify(run, null, 2));
process.exit(run.sitesFailed > 0 ? 1 : 0);

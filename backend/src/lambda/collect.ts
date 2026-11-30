import { createDynamoTables } from '../adapters/aws/dynamoTable.js';
import { runCollection } from '../collector/collect.js';
import { createServices } from '../collector/services.js';

/** EventBridge Scheduler から1日1回呼ばれる。結果の詳細は collectionRuns テーブルと sourceSites.lastResult に残る。 */
export const handler = async (): Promise<Record<string, unknown>> => {
  const run = await runCollection(createDynamoTables(process.env.TABLE_PREFIX ?? ''), createServices(process.env));
  console.log(JSON.stringify({
    runId: run.runId,
    sitesProcessed: run.sitesProcessed,
    sitesSucceeded: run.sitesSucceeded,
    sitesFailed: run.sitesFailed,
    eventsAdded: run.eventsAdded,
    eventsUpdated: run.eventsUpdated,
    geminiCalls: run.geminiCalls,
  }));
  return { runId: run.runId, sitesFailed: run.sitesFailed };
};

import { CognitoAuth } from '../adapters/aws/cognitoAuth.js';
import { createDynamoTables } from '../adapters/aws/dynamoTable.js';
import { createLambdaHandler } from '../adapters/aws/lambdaApi.js';
import { createGeocoderFromEnv } from '../adapters/geocoderFromEnv.js';
import { S3Storage } from '../adapters/aws/s3Storage.js';
import { SesMailer } from '../adapters/aws/sesMailer.js';
import { loadConfig } from '../core/config.js';

function required(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`環境変数 ${name} が未設定です`);
  return v;
}

// 初期化時に環境変数が足りなければ失敗させ、設定ミスを最初のリクエストで気づけるようにする。
export const handler = createLambdaHandler({
  tables: createDynamoTables(process.env.TABLE_PREFIX ?? ''),
  auth: new CognitoAuth(required('COGNITO_USER_POOL_ID'), required('COGNITO_CLIENT_ID')),
  storage: new S3Storage(required('ASSET_BUCKET')),
  mailer: new SesMailer(),
  geocoder: createGeocoderFromEnv(process.env),
  config: loadConfig(process.env),
});

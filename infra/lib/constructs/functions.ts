import { Duration, RemovalPolicy, Stack } from 'aws-cdk-lib';
import type * as cognito from 'aws-cdk-lib/aws-cognito';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as logs from 'aws-cdk-lib/aws-logs';
import type * as s3 from 'aws-cdk-lib/aws-s3';
import { Construct } from 'constructs';
import { assertBackendBundled, BACKEND_DIST_DIR, STAGE_NAME, type DeployConfig } from '../config';
import type { DataTables, TableKey } from './data';

export interface FunctionsProps {
  config: DeployConfig;
  data: DataTables;
  bucket: s3.IBucket;
  assetBaseUrl: string;
  userPool: cognito.IUserPool;
  userPoolClient: cognito.IUserPoolClient;
}

/** collect 関数が読み書きするテーブル(backend/src/collector/collect.ts。事業者の権限の失効も collect の後に行う)。 */
const COLLECT_TABLES: readonly TableKey[] = ['events', 'sourceSites', 'collectionRuns', 'businesses', 'guests'];
const ALL_TABLES: readonly TableKey[] = [
  'guests', 'events', 'reservations', 'visits', 'submissions',
  'businesses', 'businessLinks', 'listingRequests', 'threadMessages', 'attributes', 'logs', 'sourceSites', 'collectionRuns',
];

/**
 * Lambda 2本(api / collect)。どちらも VPC には入れない(NAT Gateway を作らない)。
 * コードは `backend/dist/*.js`(`npm run bundle` の出力。CJS で AWS SDK を含む)を使う。
 */
/** 座標取得(Google Geocoding)の設定。キーが無ければ渡さず、backend は国土地理院だけで探す。 */
function geocodeEnv(config: DeployConfig): Record<string, string> {
  return {
    GEOCODE_MAX_PER_RUN: String(config.geocodeMaxPerRun),
    ...(config.googleGeocodingApiKey ? { GOOGLE_GEOCODING_API_KEY: config.googleGeocodingApiKey } : {}),
  };
}

export class BackendFunctions extends Construct {
  public readonly apiFunction: lambda.Function;
  public readonly collectFunction: lambda.Function;

  constructor(scope: Construct, id: string, props: FunctionsProps) {
    super(scope, id);
    assertBackendBundled();
    const { config, data, bucket } = props;
    const stack = Stack.of(this);
    const code = lambda.Code.fromAsset(BACKEND_DIST_DIR);

    const common = {
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      memorySize: 256,
      code,
    };

    // ---- api: HTTP API (payload v2) から呼ばれる ----
    this.apiFunction = new lambda.Function(this, 'Api', {
      ...common,
      description: 'ehime-navi-v2 HTTP API',
      handler: 'api.handler',
      timeout: Duration.seconds(15),
      logGroup: this.logGroup('ApiLogs'),
      environment: {
        TABLE_PREFIX: config.tablePrefix,
        ASSET_BUCKET: bucket.bucketName,
        ASSET_BASE_URL: props.assetBaseUrl,
        COGNITO_USER_POOL_ID: props.userPool.userPoolId,
        COGNITO_CLIENT_ID: props.userPoolClient.userPoolClientId,
        OPERATOR_EMAIL: config.operatorEmail,
        SENDER_EMAIL: config.senderEmail,
        ADMIN_API_KEY: config.adminApiKey,
        STAGE_PREFIX: STAGE_NAME,
        // 利用者の掲載の掲載期間(承認日からの日数。実証実験の間は90日)。
        LISTING_MAX_DAYS: String(config.listingMaxDays),
        ...geocodeEnv(config),
      },
    });
    data.grantReadWrite(this.apiFunction, ALL_TABLES);

    // 署名付きURL(PUT)の発行に使う。署名に使う権限は PutObject のみ。
    // 画像の読み出しは CloudFront(OAC)が行うので GetObject は与えない。
    this.apiFunction.addToRolePolicy(new iam.PolicyStatement({
      actions: ['s3:PutObject'],
      resources: [bucket.arnForObjects('uploads/*')],
    }));
    this.apiFunction.addToRolePolicy(new iam.PolicyStatement({
      actions: ['cognito-idp:AdminCreateUser', 'cognito-idp:AdminSetUserPassword', 'cognito-idp:AdminInitiateAuth'],
      resources: [props.userPool.userPoolArn],
    }));
    this.apiFunction.addToRolePolicy(new iam.PolicyStatement({
      actions: ['ses:SendEmail'],
      resources: this.sesIdentityArns(stack, [config.senderEmail, config.operatorEmail]),
    }));

    // ---- collect: EventBridge Scheduler から1日1回 ----
    this.collectFunction = new lambda.Function(this, 'Collect', {
      ...common,
      description: 'ehime-navi-v2 event collector (daily)',
      handler: 'collect.handler',
      timeout: Duration.minutes(10),
      // 失敗時の自動再試行は無効。再試行で Gemini の無料枠とログ量を消費しないため。
      retryAttempts: 0,
      logGroup: this.logGroup('CollectLogs'),
      environment: {
        TABLE_PREFIX: config.tablePrefix,
        GEMINI_API_KEY: config.geminiApiKey,
        GEMINI_MODEL: config.geminiModel,
        // 429(上限)で再試行しないこと、日次の呼び出し上限、呼び出し間隔(backend/src/collector)。
        GEMINI_DAILY_BUDGET: String(config.geminiDailyBudget),
        GEMINI_MIN_INTERVAL_MS: String(config.geminiMinIntervalMs),
        // 収集時の User-Agent に連絡先として載る(backend/src/collector/services.ts)。
        OPERATOR_EMAIL: config.operatorEmail,
        ...geocodeEnv(config),
      },
    });
    data.grantReadWrite(this.collectFunction, COLLECT_TABLES);
  }

  /** ログ保持は14日(コスト抑制)。スタック削除時にログも消す。 */
  private logGroup(id: string): logs.LogGroup {
    return new logs.LogGroup(this, id, {
      retention: logs.RetentionDays.TWO_WEEKS,
      removalPolicy: RemovalPolicy.DESTROY,
    });
  }

  /** SES v2 SendEmail は送信元ID(サンドボックス中は宛先IDも)の ARN に対して認可される。 */
  private sesIdentityArns(stack: Stack, emails: string[]): string[] {
    return [...new Set(emails)].map((email) => stack.formatArn({
      service: 'ses',
      resource: 'identity',
      resourceName: email,
    }));
  }
}

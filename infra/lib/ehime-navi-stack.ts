import { CfnOutput, Stack, Tags, type StackProps } from 'aws-cdk-lib';
import type { Construct } from 'constructs';
import { STAGE_NAME, type DeployConfig } from './config';
import { BackendHttpApi } from './constructs/api';
import { GuestAuth } from './constructs/auth';
import { DataTables } from './constructs/data';
import { BackendFunctions } from './constructs/functions';
import { BillingAlert, MailIdentities } from './constructs/notifications';
import { CollectSchedule } from './constructs/schedule';
import { ImageStorage } from './constructs/storage';
import { WebHosting } from './constructs/web';

export interface EhimeNaviStackProps extends StackProps {
  config: DeployConfig;
}

/**
 * えひめファミリーナビ v2 の全リソースを1スタックに置く(実験規模なので分割しない)。
 * VPC / NAT Gateway / Bedrock は作らない。
 */
export class EhimeNaviStack extends Stack {
  constructor(scope: Construct, id: string, props: EhimeNaviStackProps) {
    super(scope, id, props);
    const { config } = props;
    Tags.of(this).add('Project', 'ehime-navi-v2');

    const data = new DataTables(this, 'Data', {
      tablePrefix: config.tablePrefix,
      removalPolicy: config.removalPolicy,
    });
    const auth = new GuestAuth(this, 'Auth', { removalPolicy: config.removalPolicy });
    const storage = new ImageStorage(this, 'Storage', { removalPolicy: config.removalPolicy });

    const fns = new BackendFunctions(this, 'Functions', {
      config,
      data,
      bucket: storage.bucket,
      assetBaseUrl: storage.assetBaseUrl,
      userPool: auth.userPool,
      userPoolClient: auth.userPoolClient,
    });
    const api = new BackendHttpApi(this, 'HttpApi', {
      apiFunction: fns.apiFunction,
      userPool: auth.userPool,
      userPoolClient: auth.userPoolClient,
    });
    const web = new WebHosting(this, 'Web', {
      mapsApiKey: config.mapsApiKey,
      shareApi: { domain: api.apiDomain, stage: STAGE_NAME },
    });
    // 共有リンクのページが、アプリへの転送先と og:url / og:image を絶対URLで書くため。
    // (CloudFront → API の参照と向きが逆なので循環しない: Lambda の環境変数 → CloudFront → API 本体)
    fns.apiFunction.addEnvironment('WEB_APP_URL', web.siteUrl);
    new CollectSchedule(this, 'CollectSchedule', { collectFunction: fns.collectFunction });

    new MailIdentities(this, 'Mail', { senderEmail: config.senderEmail, operatorEmail: config.operatorEmail });
    new BillingAlert(this, 'Billing', { operatorEmail: config.operatorEmail, limitUsd: config.budgetUsd });

    new CfnOutput(this, 'ApiUrl', {
      value: api.apiUrl,
      description: 'フロントの --dart-define=API_BASE_URL に渡す値(ステージ prod 込み)',
    });
    new CfnOutput(this, 'WebAppUrl', {
      value: web.siteUrl,
      description: web.deploysBuild
        ? 'ブラウザ版アプリのURL(app/build/web をデプロイ済み)'
        : 'ブラウザ版アプリのURL。app/build/web が無かったため中身は空(flutter build web 後に再デプロイ)',
    });
    new CfnOutput(this, 'UserPoolId', { value: auth.userPool.userPoolId });
    new CfnOutput(this, 'ClientId', { value: auth.userPoolClient.userPoolClientId });
    new CfnOutput(this, 'AssetBaseUrl', { value: storage.assetBaseUrl, description: 'imageUrl = AssetBaseUrl + "/" + imageKey' });
    new CfnOutput(this, 'AssetBucketName', { value: storage.bucket.bucketName });
    new CfnOutput(this, 'TablePrefix', { value: config.tablePrefix });
    new CfnOutput(this, 'TableNames', {
      value: JSON.stringify(data.tableNames),
      description: 'DynamoDB テーブル名(キー名 → 実名)',
    });
  }
}

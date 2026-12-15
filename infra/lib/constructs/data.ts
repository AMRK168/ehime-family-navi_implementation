import { RemovalPolicy } from 'aws-cdk-lib';
import * as dynamodb from 'aws-cdk-lib/aws-dynamodb';
import type * as iam from 'aws-cdk-lib/aws-iam';
import { Construct } from 'constructs';

/**
 * backend/src/core/tables.ts の TABLE_DEFS と同じ内容。
 * テーブル名は `${TABLE_PREFIX}${キー名}`(例: ehime-navi-v2-businesses)。キー属性はすべて文字列型。
 * backend を変更したらここも合わせる(backend は別パッケージのため import できない)。
 */
export const TABLE_DEFS = {
  guests: { pk: 'userId' },
  events: { pk: 'eventId' },
  reservations: { pk: 'userId', sk: 'reservationId' },
  visits: { pk: 'userId', sk: 'visitId' },
  submissions: { pk: 'submissionId' },
  businesses: { pk: 'businessId' },
  businessLinks: { pk: 'code' },
  listingRequests: { pk: 'requestId' },
  threadMessages: { pk: 'threadId', sk: 'messageId' },
  attributes: { pk: 'userId' },
  logs: { pk: 'logId' },
  sourceSites: { pk: 'siteId' },
  collectionRuns: { pk: 'runId' },
} as const satisfies Record<string, { pk: string; sk?: string }>;

export type TableKey = keyof typeof TABLE_DEFS;

export interface DataTablesProps {
  tablePrefix: string;
  removalPolicy: RemovalPolicy;
}

/** DynamoDB 全テーブル。オンデマンド課金、PITR は無効(コスト優先。バックアップは取らない)。 */
export class DataTables extends Construct {
  public readonly tables: Record<TableKey, dynamodb.Table>;
  /** キー名 → 実際のテーブル名(Outputs 用)。 */
  public readonly tableNames: Record<TableKey, string>;

  constructor(scope: Construct, id: string, props: DataTablesProps) {
    super(scope, id);
    const tables = {} as Record<TableKey, dynamodb.Table>;
    const names = {} as Record<TableKey, string>;

    for (const key of Object.keys(TABLE_DEFS) as TableKey[]) {
      const def: { pk: string; sk?: string } = TABLE_DEFS[key];
      const tableName = `${props.tablePrefix}${key}`;
      tables[key] = new dynamodb.Table(this, key, {
        tableName,
        partitionKey: { name: def.pk, type: dynamodb.AttributeType.STRING },
        sortKey: def.sk ? { name: def.sk, type: dynamodb.AttributeType.STRING } : undefined,
        billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
        // PITR 無効(既定)。有効にすると保存量に応じた課金が発生する。
        // removalPolicy: RETAIN なら stack を消してもテーブルが残る(再デプロイ時は同名で衝突するため
        // 手動削除か tablePrefix 変更が必要)。DESTROY なら cdk destroy でデータごと消える。
        // 選択は -c removalPolicy=retain|destroy(既定 retain)。
        removalPolicy: props.removalPolicy,
      });
      names[key] = tableName;
    }
    this.tables = tables;
    this.tableNames = names;
  }

  /** 指定テーブルだけに読み書き権限を付ける(テーブル本体のみ。インデックスは存在しない)。 */
  grantReadWrite(grantee: iam.IGrantable, keys: readonly TableKey[]): void {
    for (const key of keys) this.tables[key].grantReadWriteData(grantee);
  }
}

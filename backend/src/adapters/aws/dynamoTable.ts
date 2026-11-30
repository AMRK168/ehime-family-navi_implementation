import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import {
  DeleteCommand, DynamoDBDocumentClient, GetCommand, PutCommand, QueryCommand, ScanCommand,
} from '@aws-sdk/lib-dynamodb';
import { buildTables, type Tables } from '../../core/tables.js';
import type { KeySchema, Table } from '../../ports/table.js';

type Key = Record<string, string>;
type Items = Record<string, unknown>[];

export class DynamoTable<T extends object> implements Table<T> {
  constructor(
    private readonly doc: DynamoDBDocumentClient,
    private readonly tableName: string,
    private readonly keys: KeySchema,
  ) {}

  private keyOf(pk: string, sk?: string): Key {
    const key: Key = { [this.keys.pk]: pk };
    if (this.keys.sk) key[this.keys.sk] = sk ?? '';
    return key;
  }

  async get(pk: string, sk?: string): Promise<T | null> {
    const res = await this.doc.send(new GetCommand({ TableName: this.tableName, Key: this.keyOf(pk, sk) }));
    return (res.Item as T | undefined) ?? null;
  }

  async put(item: T): Promise<void> {
    await this.doc.send(new PutCommand({ TableName: this.tableName, Item: item as Record<string, unknown> }));
  }

  async query(pk: string): Promise<T[]> {
    const out: Items = [];
    let start: Record<string, unknown> | undefined;
    do {
      const res = await this.doc.send(new QueryCommand({
        TableName: this.tableName,
        KeyConditionExpression: '#pk = :pk',
        ExpressionAttributeNames: { '#pk': this.keys.pk },
        ExpressionAttributeValues: { ':pk': pk },
        ExclusiveStartKey: start,
      }));
      out.push(...(res.Items ?? []));
      start = res.LastEvaluatedKey;
    } while (start);
    return out as T[];
  }

  async scan(): Promise<T[]> {
    const out: Items = [];
    let start: Record<string, unknown> | undefined;
    do {
      const res = await this.doc.send(new ScanCommand({ TableName: this.tableName, ExclusiveStartKey: start }));
      out.push(...(res.Items ?? []));
      start = res.LastEvaluatedKey;
    } while (start);
    return out as T[];
  }

  async delete(pk: string, sk?: string): Promise<void> {
    await this.doc.send(new DeleteCommand({ TableName: this.tableName, Key: this.keyOf(pk, sk) }));
  }
}

/** テーブル名は TABLE_PREFIX + TABLE_DEFS のキー名(例: prefix + "listerCodes")。 */
export function createDynamoTables(prefix: string): Tables {
  const doc = DynamoDBDocumentClient.from(new DynamoDBClient({}), { marshallOptions: { removeUndefinedValues: true } });
  return buildTables(<T extends object>(name: string, keys: KeySchema) => new DynamoTable<T>(doc, `${prefix}${name}`, keys));
}

export interface KeySchema {
  /** パーティションキーの属性名 */
  pk: string;
  /** ソートキーの属性名(複合キーのテーブルのみ) */
  sk?: string;
}

/** 業務ロジックが依存するデータ層。実装はローカルJSONとDynamoDBの2つ。 */
export interface Table<T extends object> {
  get(pk: string, sk?: string): Promise<T | null>;
  put(item: T): Promise<void>;
  /** 同じパーティションキーを持つ全件。 */
  query(pk: string): Promise<T[]>;
  scan(): Promise<T[]>;
  delete(pk: string, sk?: string): Promise<void>;
}

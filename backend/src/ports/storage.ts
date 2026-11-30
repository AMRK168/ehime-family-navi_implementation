export interface PresignInput {
  key: string;
  contentType: string;
  /** 指定されたときは署名条件に含める(クライアントはこの長さで PUT する)。 */
  contentLength?: number;
  /** ローカル実装がアップロードURLを組み立てるためのオリジン。AWS実装は使わない。 */
  baseUrl?: string;
}

export interface StoragePort {
  presign(input: PresignInput): Promise<{ uploadUrl: string }>;
}

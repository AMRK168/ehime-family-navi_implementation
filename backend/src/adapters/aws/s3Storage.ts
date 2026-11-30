import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import type { PresignInput, StoragePort } from '../../ports/storage.js';

const URL_TTL_SEC = 300;

/** 署名付きPUT URL。ContentType は署名に含まれるため、クライアントは同じ Content-Type で PUT する。 */
export class S3Storage implements StoragePort {
  constructor(
    private readonly bucket: string,
    private readonly client = new S3Client({}),
  ) {}

  async presign(input: PresignInput): Promise<{ uploadUrl: string }> {
    const command = new PutObjectCommand({
      Bucket: this.bucket,
      Key: input.key,
      ContentType: input.contentType,
      ContentLength: input.contentLength,
    });
    return { uploadUrl: await getSignedUrl(this.client, command, { expiresIn: URL_TTL_SEC }) };
  }
}

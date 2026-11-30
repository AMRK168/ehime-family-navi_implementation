import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { IMAGE_KEY_RE } from '../../core/images.js';
import type { PresignInput, StoragePort } from '../../ports/storage.js';

/** presign の代替。画像は .local-data/uploads に保存し、サーバーが /_local/files で配信する。 */
export class LocalStorage implements StoragePort {
  constructor(
    private readonly dir: string,
    private readonly defaultBaseUrl: string,
  ) {}

  async presign(input: PresignInput): Promise<{ uploadUrl: string }> {
    return { uploadUrl: `${input.baseUrl ?? this.defaultBaseUrl}/_local/upload/${input.key}` };
  }

  /** key は uploads/<uuid>.<ext> の形だけ受け付ける(パス traversal 防止)。 */
  private pathOf(key: string): string {
    if (!IMAGE_KEY_RE.test(key)) throw new Error('invalid image key');
    return join(this.dir, key);
  }

  async save(key: string, data: Buffer): Promise<void> {
    const file = this.pathOf(key);
    await mkdir(dirname(file), { recursive: true });
    await writeFile(file, data);
  }

  async read(key: string): Promise<Buffer | null> {
    try {
      return await readFile(this.pathOf(key));
    } catch (err) {
      if ((err as NodeJS.ErrnoException).code === 'ENOENT') return null;
      throw err;
    }
  }
}

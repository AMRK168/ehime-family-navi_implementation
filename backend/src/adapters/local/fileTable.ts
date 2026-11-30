import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { buildTables, type Tables } from '../../core/tables.js';
import type { KeySchema, Table } from '../../ports/table.js';

/**
 * 1テーブル = 1つのJSONファイル(キー → アイテムのマップ)。
 * 操作のたびにファイルを読み直すので、サーバーと seed/collect-local スクリプトを別プロセスで動かしても整合する。
 * 同一プロセス内の読み書きは直列化し、書き込みは一時ファイル経由で置き換える。
 */
export class FileTable<T extends object> implements Table<T> {
  private queue: Promise<unknown> = Promise.resolve();

  constructor(
    private readonly file: string,
    private readonly keys: KeySchema,
  ) {}

  private serialized<R>(fn: () => Promise<R>): Promise<R> {
    const run = this.queue.then(fn);
    this.queue = run.catch(() => undefined);
    return run;
  }

  private keyOf(pk: string, sk?: string): string {
    return this.keys.sk ? `${pk}\u0000${sk ?? ''}` : pk;
  }

  private async read(): Promise<Record<string, T>> {
    try {
      return JSON.parse(await readFile(this.file, 'utf8')) as Record<string, T>;
    } catch (err) {
      if ((err as NodeJS.ErrnoException).code === 'ENOENT') return {};
      throw err;
    }
  }

  private async write(data: Record<string, T>): Promise<void> {
    await mkdir(dirname(this.file), { recursive: true });
    const tmp = `${this.file}.tmp`;
    await writeFile(tmp, JSON.stringify(data, null, 2), 'utf8');
    // Windows では、別のプロセス(同時に動いているローカルAPI、ウイルス対策ソフト等)がファイルを開いている間、
    // 置き換えの rename が EPERM / EBUSY で失敗することがある。短い待ちを挟んで数回やり直す。
    for (let attempt = 0; ; attempt++) {
      try {
        await rename(tmp, this.file);
        return;
      } catch (err) {
        const code = (err as NodeJS.ErrnoException).code;
        if ((code !== 'EPERM' && code !== 'EBUSY') || attempt >= 8) throw err;
        await new Promise((r) => setTimeout(r, 50 * (attempt + 1)));
      }
    }
  }

  get(pk: string, sk?: string): Promise<T | null> {
    return this.serialized(async () => (await this.read())[this.keyOf(pk, sk)] ?? null);
  }

  put(item: T): Promise<void> {
    return this.serialized(async () => {
      const rec = item as Record<string, unknown>;
      const pk = rec[this.keys.pk];
      const sk = this.keys.sk ? rec[this.keys.sk] : undefined;
      if (typeof pk !== 'string' || (this.keys.sk && typeof sk !== 'string')) {
        throw new Error(`主キーが文字列ではありません: ${this.file}`);
      }
      const data = await this.read();
      data[this.keyOf(pk, sk as string | undefined)] = item;
      await this.write(data);
    });
  }

  query(pk: string): Promise<T[]> {
    return this.serialized(async () =>
      Object.values(await this.read()).filter((item) => (item as Record<string, unknown>)[this.keys.pk] === pk));
  }

  scan(): Promise<T[]> {
    return this.serialized(async () => Object.values(await this.read()));
  }

  delete(pk: string, sk?: string): Promise<void> {
    return this.serialized(async () => {
      const data = await this.read();
      delete data[this.keyOf(pk, sk)];
      await this.write(data);
    });
  }
}

export function createLocalTables(dataDir: string): Tables {
  return buildTables(<T extends object>(name: string, keys: KeySchema) => new FileTable<T>(join(dataDir, `${name}.json`), keys));
}

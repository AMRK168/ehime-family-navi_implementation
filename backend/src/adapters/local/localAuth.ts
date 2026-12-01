import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { unauthorized } from '../../core/http.js';
import { newId } from '../../core/ids.js';
import type { AuthProvider, GuestSession, RefreshedSession } from '../../ports/auth.js';

const ACCESS_TTL_SEC = 3600;
/** AWS(Cognito)と同じ365日。使っても延びないため、実験期間を覆う長さにする。 */
const REFRESH_TTL_SEC = 365 * 24 * 3600;

interface TokenPayload {
  sub: string;
  typ: 'access' | 'refresh';
  exp: number;
}

/** LOCAL_TOKEN_SECRET があればそれを、無ければ .local-data に保存した値を再利用する(起動ごとに変えない)。 */
export async function loadTokenSecret(dataDir: string, fromEnv: string | undefined): Promise<string> {
  if (fromEnv) return fromEnv;
  const file = join(dataDir, 'token-secret');
  try {
    const saved = (await readFile(file, 'utf8')).trim();
    if (saved) return saved;
  } catch (err) {
    if ((err as NodeJS.ErrnoException).code !== 'ENOENT') throw err;
  }
  const generated = randomBytes(32).toString('hex');
  await mkdir(dirname(file), { recursive: true });
  await writeFile(file, generated, 'utf8');
  return generated;
}

/** HMAC-SHA256 署名の簡易トークン(ローカル開発専用。Cognito の代替)。 */
export class LocalAuth implements AuthProvider {
  constructor(private readonly secret: string) {}

  private sign(payload: TokenPayload): string {
    const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
    const sig = createHmac('sha256', this.secret).update(body).digest('base64url');
    return `${body}.${sig}`;
  }

  /** 署名・種別・期限が正しければ payload、そうでなければ null。 */
  private open(token: string, typ: TokenPayload['typ']): TokenPayload | null {
    const [body, sig, extra] = token.split('.');
    if (!body || !sig || extra !== undefined) return null;
    const expected = createHmac('sha256', this.secret).update(body).digest();
    const given = Buffer.from(sig, 'base64url');
    if (given.length !== expected.length || !timingSafeEqual(given, expected)) return null;
    try {
      const payload = JSON.parse(Buffer.from(body, 'base64url').toString('utf8')) as TokenPayload;
      if (payload.typ !== typ || typeof payload.sub !== 'string' || payload.exp * 1000 < Date.now()) return null;
      return payload;
    } catch {
      return null;
    }
  }

  private issue(sub: string, typ: TokenPayload['typ'], ttlSec: number): string {
    return this.sign({ sub, typ, exp: Math.floor(Date.now() / 1000) + ttlSec });
  }

  /** ローカルサーバーが Authorization ヘッダから userId を取り出すのに使う。 */
  verifyAccessToken(token: string): string | null {
    return this.open(token, 'access')?.sub ?? null;
  }

  async issueGuest(): Promise<GuestSession> {
    const userId = newId('usr');
    return {
      userId,
      accessToken: this.issue(userId, 'access', ACCESS_TTL_SEC),
      refreshToken: this.issue(userId, 'refresh', REFRESH_TTL_SEC),
      expiresIn: ACCESS_TTL_SEC,
    };
  }

  async refresh(refreshToken: string): Promise<RefreshedSession> {
    const payload = this.open(refreshToken, 'refresh');
    if (!payload) throw unauthorized('リフレッシュトークンが無効です');
    return { userId: payload.sub, accessToken: this.issue(payload.sub, 'access', ACCESS_TTL_SEC), expiresIn: ACCESS_TTL_SEC };
  }
}

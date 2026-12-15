// 運営の管理画面(ローカル専用)。operator_console_spec_v2.md 3章。
// 起動: リポジトリの直下で `node admin/server.ts`(Node 22.6 以上の型の除去で動く。追加のパッケージは使わない)。
//
// 守り:
//  - 127.0.0.1 だけで待ち受ける。
//  - 起動のたびに合言葉(32バイトの乱数)を作り、画面の HTML に埋め込む。
//    /api/* は X-Console-Token が合言葉と一致し、Host が 127.0.0.1:{port} か localhost:{port} のときだけ受け付ける。
//  - 運営用 API キーはサーバーの中だけで使い、ブラウザには渡さない。中継するのは /api/admin/* だけ。
//  - リクエストのボディ(電話番号を含む)はログに出さない。
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { dirname, extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const ADMIN_DIR = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(ADMIN_DIR, '..');
const PUBLIC_DIR = join(ADMIN_DIR, 'public');
const ENV_FILE = join(REPO_ROOT, 'backend', '.env.deploy');
const DEFAULT_BASE_URL = 'https://bodbx4x6bh.execute-api.ap-southeast-2.amazonaws.com/prod';
const DEFAULT_PORT = 4100;
const BODY_LIMIT = 1024 * 1024;
const UPSTREAM_TIMEOUT_MS = 30_000;
const TOKEN_PLACEHOLDER = '__CONSOLE_TOKEN__';
const PROXY_PREFIX = '/api/admin/';
const PROXY_METHODS = new Set(['GET', 'POST', 'PUT', 'DELETE']);

const CONTENT_TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
};

const SECURITY_HEADERS: Record<string, string> = {
  'Cache-Control': 'no-store',
  'X-Frame-Options': 'DENY',
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'Content-Security-Policy':
    "default-src 'self'; img-src 'self' https: data:; style-src 'self'; script-src 'self'; connect-src 'self'",
};

interface Settings {
  port: number;
  baseUrl: string;
  apiKey: string;
  keySource: string;
}

/** KEY=VALUE の行を読む。空行・# のコメントは無視し、値を囲む引用符は外す。 */
function parseEnvFile(file: string): Record<string, string> {
  if (!existsSync(file)) return {};
  const out: Record<string, string> = {};
  const text = readFileSync(file, 'utf8').replace(/^\uFEFF/, '');
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (line === '' || line.startsWith('#')) continue;
    const body = line.startsWith('export ') ? line.slice(7) : line;
    const eq = body.indexOf('=');
    if (eq <= 0) continue;
    const key = body.slice(0, eq).trim();
    let value = body.slice(eq + 1).trim();
    const q = value[0];
    if (value.length >= 2 && (q === '"' || q === "'") && value.endsWith(q)) value = value.slice(1, -1);
    out[key] = value;
  }
  return out;
}

function fatal(message: string): never {
  console.error(`[admin] ${message}`);
  process.exit(1);
}

function loadSettings(env: NodeJS.ProcessEnv): Settings {
  const rawPort = env.ADMIN_CONSOLE_PORT?.trim() || String(DEFAULT_PORT);
  const port = Number(rawPort);
  if (!Number.isInteger(port) || port < 1 || port > 65535) fatal('ADMIN_CONSOLE_PORT は 1〜65535 の整数で指定してください');

  // 環境変数を優先し、無いものだけ backend/.env.deploy から読む。
  const envKey = env.ADMIN_API_KEY?.trim() ?? '';
  const envBase = env.ADMIN_API_BASE_URL?.trim() ?? '';
  const file = envKey && envBase ? {} : parseEnvFile(ENV_FILE);
  const apiKey = envKey || file.ADMIN_API_KEY?.trim() || '';
  const keySource = envKey ? '環境変数' : apiKey ? 'backend/.env.deploy' : '未設定';
  const rawBase = envBase || file.ADMIN_API_BASE_URL?.trim() || DEFAULT_BASE_URL;

  let baseUrl: string;
  try {
    const u = new URL(rawBase);
    if (u.protocol !== 'https:' && u.protocol !== 'http:') throw new Error('scheme');
    if (u.search || u.hash || u.username || u.password) throw new Error('extra');
    baseUrl = u.toString().replace(/\/+$/, '');
  } catch {
    fatal('ADMIN_API_BASE_URL は http(s) の URL で指定してください(クエリ・認証情報は付けない)');
  }
  return { port, baseUrl, apiKey, keySource };
}

const settings = loadSettings(process.env);
const consoleToken = randomBytes(32).toString('hex');
const allowedHosts = new Set([`127.0.0.1:${settings.port}`, `localhost:${settings.port}`]);

function sha256(s: string): Buffer {
  return createHash('sha256').update(s, 'utf8').digest();
}

/** 長さの違いも漏らさないよう、ハッシュ同士を定数時間で比べる。 */
function tokenMatches(given: string | string[] | undefined): boolean {
  if (typeof given !== 'string' || given === '') return false;
  return timingSafeEqual(sha256(given), sha256(consoleToken));
}

function send(res: ServerResponse, status: number, body: string | Buffer, contentType: string, headOnly = false): void {
  const data = typeof body === 'string' ? Buffer.from(body, 'utf8') : body;
  res.writeHead(status, { ...SECURITY_HEADERS, 'Content-Type': contentType, 'Content-Length': data.length });
  res.end(headOnly ? undefined : data);
}

function sendError(res: ServerResponse, status: number, code: string, message: string): void {
  send(res, status, JSON.stringify({ error: { code, message } }), 'application/json; charset=utf-8');
}

function sendText(res: ServerResponse, status: number, text: string): void {
  send(res, status, text, 'text/plain; charset=utf-8');
}

/** ボディを上限つきで読む。上限を超えたら null(残りは読み捨てる)。 */
function readBody(req: IncomingMessage, limit: number): Promise<Buffer | null> {
  return new Promise((resolveBody, reject) => {
    const declared = Number(req.headers['content-length'] ?? 0);
    if (declared > limit) {
      req.resume();
      resolveBody(null);
      return;
    }
    const chunks: Buffer[] = [];
    let size = 0;
    let tooLarge = false;
    req.on('data', (chunk: Buffer) => {
      if (tooLarge) return;
      size += chunk.length;
      if (size > limit) {
        tooLarge = true;
        chunks.length = 0;
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolveBody(tooLarge ? null : Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

function log(method: string, path: string, status: number): void {
  // パスと結果だけを出す(ボディ・クエリ・ヘッダーは出さない)。
  console.log(`${new Date().toISOString()} ${method} ${path} -> ${status}`);
}

/** /api/admin/... のパスの各部分に、.. や区切り文字が紛れていないか。 */
function safeProxyPath(pathname: string): boolean {
  for (const seg of pathname.split('/').slice(1)) {
    let decoded: string;
    try {
      decoded = decodeURIComponent(seg);
    } catch {
      return false;
    }
    if (decoded === '.' || decoded === '..' || /[/\\\0]/.test(decoded)) return false;
  }
  return true;
}

async function handleApi(req: IncomingMessage, res: ServerResponse, url: URL): Promise<number> {
  const method = req.method ?? 'GET';
  if (!tokenMatches(req.headers['x-console-token'])) {
    req.resume();
    sendError(res, 403, 'FORBIDDEN', '管理画面の合言葉が一致しません。画面を開き直してください');
    return 403;
  }
  if (!url.pathname.startsWith(PROXY_PREFIX)) {
    req.resume();
    sendError(res, 404, 'NOT_FOUND', 'このAPIは中継しません(/api/admin/ だけ)');
    return 404;
  }
  if (!PROXY_METHODS.has(method)) {
    req.resume();
    sendError(res, 405, 'METHOD_NOT_ALLOWED', 'この操作は中継しません');
    return 405;
  }
  if (!safeProxyPath(url.pathname)) {
    req.resume();
    sendError(res, 400, 'VALIDATION_ERROR', 'パスが不正です');
    return 400;
  }

  const raw = await readBody(req, BODY_LIMIT);
  if (raw === null) {
    sendError(res, 413, 'PAYLOAD_TOO_LARGE', '送る内容が大きすぎます(1MBまで)');
    return 413;
  }
  const hasBody = raw.length > 0 && method !== 'GET';
  const bodyText = hasBody ? raw.toString('utf8') : undefined;
  if (bodyText !== undefined) {
    try {
      JSON.parse(bodyText);
    } catch {
      sendError(res, 400, 'VALIDATION_ERROR', 'ボディは JSON で送ってください');
      return 400;
    }
  }
  if (!settings.apiKey) {
    sendError(res, 500, 'CONFIG_ERROR', 'ADMIN_API_KEY が設定されていません。管理画面のサーバーを設定し直してください');
    return 500;
  }

  const target = `${settings.baseUrl}${url.pathname.slice('/api'.length)}${url.search}`;
  const headers: Record<string, string> = { 'X-Admin-Key': settings.apiKey, Accept: 'application/json' };
  if (bodyText !== undefined) headers['Content-Type'] = 'application/json';
  let upstream: Response;
  try {
    upstream = await fetch(target, {
      method,
      headers,
      body: bodyText,
      redirect: 'error', // 転送先にキーを送らない
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
  } catch (err) {
    console.error(`[admin] 中継に失敗しました: ${err instanceof Error ? err.name : 'Error'}`);
    sendError(res, 502, 'UPSTREAM_ERROR', '運営用APIに接続できませんでした。ネットワークと ADMIN_API_BASE_URL を確認してください');
    return 502;
  }
  const data = Buffer.from(await upstream.arrayBuffer());
  const type = upstream.headers.get('content-type') ?? 'application/json; charset=utf-8';
  send(res, upstream.status, data, type);
  return upstream.status;
}

async function serveStatic(req: IncomingMessage, res: ServerResponse, url: URL): Promise<number> {
  const headOnly = req.method === 'HEAD';
  let decoded: string;
  try {
    decoded = decodeURIComponent(url.pathname);
  } catch {
    sendText(res, 400, 'Bad Request');
    return 400;
  }
  const rel = decoded === '/' ? 'index.html' : decoded.replace(/^[/\\]+/, '');
  const file = resolve(PUBLIC_DIR, rel);
  const segments = rel.split(/[/\\]/);
  const inside = file.startsWith(PUBLIC_DIR + sep);
  const type = CONTENT_TYPES[extname(file).toLowerCase()];
  if (decoded.includes('\0') || !inside || segments.some((s) => s.startsWith('.')) || !type) {
    sendText(res, 404, 'Not Found');
    return 404;
  }
  try {
    const info = await stat(file);
    if (!info.isFile()) throw new Error('not a file');
  } catch {
    sendText(res, 404, 'Not Found');
    return 404;
  }
  if (file === join(PUBLIC_DIR, 'index.html')) {
    const html = (await readFile(file, 'utf8')).replaceAll(TOKEN_PLACEHOLDER, consoleToken);
    send(res, 200, html, type, headOnly);
  } else {
    send(res, 200, await readFile(file), type, headOnly);
  }
  return 200;
}

async function route(req: IncomingMessage, res: ServerResponse): Promise<void> {
  const method = req.method ?? 'GET';
  let url: URL;
  try {
    url = new URL(req.url ?? '/', 'http://127.0.0.1');
  } catch {
    sendText(res, 400, 'Bad Request');
    return;
  }
  const isApi = url.pathname === '/api' || url.pathname.startsWith('/api/');
  // ほかのサイト(DNS の付け替えを含む)からの要求を拒む。画面の HTML(合言葉入り)も同じ条件でしか返さない。
  const host = (req.headers.host ?? '').toLowerCase();
  if (!allowedHosts.has(host)) {
    req.resume();
    if (isApi) sendError(res, 403, 'FORBIDDEN', 'Host が許可されていません');
    else sendText(res, 403, 'Forbidden');
    if (isApi) log(method, url.pathname, 403);
    return;
  }
  if (isApi) {
    log(method, url.pathname, await handleApi(req, res, url));
    return;
  }
  if (method !== 'GET' && method !== 'HEAD') {
    req.resume();
    sendText(res, 405, 'Method Not Allowed');
    return;
  }
  await serveStatic(req, res, url);
}

const server = createServer((req, res) => {
  route(req, res).catch((err: unknown) => {
    console.error(`[admin] 処理に失敗しました: ${err instanceof Error ? err.message : 'unknown'}`);
    if (res.headersSent) res.destroy();
    else sendError(res, 500, 'INTERNAL_ERROR', '管理画面のサーバーで問題が起きました');
  });
});

server.on('error', (err: NodeJS.ErrnoException) => {
  if (err.code === 'EADDRINUSE') fatal(`ポート ${settings.port} は使用中です。ADMIN_CONSOLE_PORT で別のポートを指定してください`);
  fatal(`起動できませんでした: ${err.message}`);
});

server.listen(settings.port, '127.0.0.1', () => {
  console.log('運営の管理画面を起動しました(このPCの中だけで動きます)');
  console.log(`  画面:    http://127.0.0.1:${settings.port}/`);
  console.log(`  中継先:  ${settings.baseUrl}`);
  console.log(`  運営用キー: ${settings.keySource}`);
  if (!settings.apiKey) console.log('  ADMIN_API_KEY が見つからないため、API の操作はすべて失敗します');
  console.log('  終了は Ctrl+C');
});

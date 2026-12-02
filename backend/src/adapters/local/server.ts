import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { contentTypeOfKey, IMAGE_KEY_RE, MAX_IMAGE_BYTES } from '../../core/images.js';
import { fail, type ApiResponse } from '../../core/http.js';
import { handle } from '../../core/router.js';
import { createLocalRuntime, type LocalRuntime } from './localDeps.js';

const API_BODY_LIMIT = 1024 * 1024;
const UPLOAD_PREFIX = '/_local/upload/';
const FILES_PREFIX = '/_local/files/';

class PayloadTooLarge extends Error {}

function setCors(res: ServerResponse): void {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,POST,PUT,DELETE,OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Authorization,Content-Type,X-Admin-Key,X-Lister-Code');
}

function sendJson(res: ServerResponse, r: ApiResponse): void {
  if (r.html !== undefined) {
    res.writeHead(r.status, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(r.html);
    return;
  }
  res.writeHead(r.status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(r.body));
}

function readBody(req: IncomingMessage, limit: number): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const declared = Number(req.headers['content-length'] ?? 0);
    if (declared > limit) {
      req.resume(); // 残りを読み捨てて、クライアントが応答を受け取れるようにする
      reject(new PayloadTooLarge());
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
        reject(new PayloadTooLarge());
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

async function handleUpload(rt: LocalRuntime, req: IncomingMessage, res: ServerResponse, key: string): Promise<void> {
  const expectedType = contentTypeOfKey(key);
  const given = (req.headers['content-type'] ?? '').split(';')[0]?.trim();
  if (!IMAGE_KEY_RE.test(key) || !expectedType || given !== expectedType) {
    sendJson(res, fail('VALIDATION_ERROR', 400, 'キーまたは Content-Type が不正です'));
    return;
  }
  const data = await readBody(req, MAX_IMAGE_BYTES);
  if (data.length === 0) {
    sendJson(res, fail('VALIDATION_ERROR', 400, '空のファイルです'));
    return;
  }
  await rt.storage.save(key, data);
  res.writeHead(200);
  res.end();
}

async function handleFile(rt: LocalRuntime, res: ServerResponse, key: string): Promise<void> {
  const type = contentTypeOfKey(key);
  const data = type ? await rt.storage.read(key) : null;
  if (!type || !data) {
    sendJson(res, fail('NOT_FOUND', 404, '見つかりませんでした'));
    return;
  }
  res.writeHead(200, { 'Content-Type': type, 'Content-Length': data.length, 'Cache-Control': 'public, max-age=3600' });
  res.end(data);
}

async function handleApi(rt: LocalRuntime, req: IncomingMessage, res: ServerResponse, url: URL): Promise<void> {
  const headers: Record<string, string> = {};
  for (const [k, v] of Object.entries(req.headers)) {
    if (typeof v === 'string') headers[k.toLowerCase()] = v;
    else if (Array.isArray(v)) headers[k.toLowerCase()] = v.join(', ');
  }
  const bearer = /^Bearer\s+(.+)$/i.exec(headers.authorization ?? '')?.[1];
  const raw = req.method === 'GET' || req.method === 'DELETE' ? Buffer.alloc(0) : await readBody(req, API_BODY_LIMIT);
  const response = await handle(
    {
      method: req.method ?? 'GET',
      path: url.pathname,
      query: Object.fromEntries(url.searchParams),
      headers,
      body: raw.length > 0 ? raw.toString('utf8') : undefined,
      userId: bearer ? rt.auth.verifyAccessToken(bearer) ?? undefined : undefined,
      origin: `http://${headers.host ?? `localhost:${rt.port}`}`,
    },
    rt.deps,
  );
  sendJson(res, response);
}

async function route(rt: LocalRuntime, req: IncomingMessage, res: ServerResponse): Promise<void> {
  setCors(res);
  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }
  const url = new URL(req.url ?? '/', 'http://localhost');
  const decode = (prefix: string) => decodeURIComponent(url.pathname.slice(prefix.length));
  if (req.method === 'PUT' && url.pathname.startsWith(UPLOAD_PREFIX)) return handleUpload(rt, req, res, decode(UPLOAD_PREFIX));
  if (req.method === 'GET' && url.pathname.startsWith(FILES_PREFIX)) return handleFile(rt, res, decode(FILES_PREFIX));
  return handleApi(rt, req, res, url);
}

const runtime = await createLocalRuntime();
createServer((req, res) => {
  route(runtime, req, res).catch((err: unknown) => {
    if (res.headersSent) {
      res.destroy();
      return;
    }
    if (err instanceof PayloadTooLarge) sendJson(res, fail('VALIDATION_ERROR', 413, 'サイズが大きすぎます'));
    else {
      console.error('server error:', err);
      sendJson(res, fail('INTERNAL_ERROR', 500, '通信に失敗しました。時間をおいてもう一度お試しください'));
    }
  });
}).listen(runtime.port, () => {
  console.log(`ehime-navi-v2 local API: http://localhost:${runtime.port}  (data: ${runtime.dataDir})`);
  if (!runtime.deps.config.adminApiKey) console.log('ADMIN_API_KEY が未設定のため /admin/* はすべて 403 になります');
});

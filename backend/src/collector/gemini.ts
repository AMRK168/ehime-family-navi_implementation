import { CollectError, errorMessage, QuotaExceededError } from './errors.js';
import { buildPrompt, EVENT_RESPONSE_SCHEMA, type PromptContext } from './geminiPrompt.js';

const ENDPOINT_BASE = 'https://generativelanguage.googleapis.com/v1beta/models';
/**
 * 既定モデル。2026-12 に gemini-3.5-flash(実際は gemini-3.6-flash に転送される)が、2千トークン程度の入力でも
 * 応答に2分前後かかり、60秒のタイムアウトで毎日4サイトが失敗した。flash-lite は同じページで同じ件数を2〜4秒で返した。
 */
export const DEFAULT_GEMINI_MODEL = 'gemini-3.5-flash-lite';
const REQUEST_TIMEOUT_MS = 60_000;
const MAX_RETRIES = 2;
const BASE_BACKOFF_MS = 1000;
/** 連続する呼び出しの最小間隔(短時間のバースト防止)。GEMINI_MIN_INTERVAL_MS で変更できる。 */
export const DEFAULT_MIN_INTERVAL_MS = 3000;

interface GeminiResponse {
  candidates?: { content?: { parts?: { text?: string }[] }; finishReason?: string }[];
  promptFeedback?: unknown;
}

/** 再試行してよいのはサーバー側の一時的な失敗(5xx)だけ。429(上限)は再試行しても通らず、かえって枠を使う。 */
function isRetryable(status: number): boolean {
  return status >= 500;
}

/** 429 の本文から、上限の種類と再開までの秒数を読み取る。 */
export function parseQuotaError(body: string): { scope: 'daily' | 'rate'; retryAfterSec?: number; detail: string } {
  let retryAfterSec: number | undefined;
  let quotaIds: string[] = [];
  try {
    const details = (JSON.parse(body) as { error?: { details?: Record<string, unknown>[] } }).error?.details ?? [];
    for (const d of details) {
      const delay = typeof d.retryDelay === 'string' ? Number.parseFloat(d.retryDelay) : Number.NaN;
      if (Number.isFinite(delay)) retryAfterSec = Math.ceil(delay);
      const violations = Array.isArray(d.violations) ? (d.violations as { quotaId?: string }[]) : [];
      quotaIds = quotaIds.concat(violations.map((v) => v.quotaId ?? ''));
    }
  } catch {
    // JSON でなければ本文の文字列から判定する。
  }
  const daily = quotaIds.some((id) => /PerDay/i.test(id)) || /per day/i.test(body);
  const detail = quotaIds.filter(Boolean).join(',') || body.replace(/\s+/g, ' ').slice(0, 160);
  return { scope: daily ? 'daily' : 'rate', retryAfterSec, detail };
}

/** 応答JSONから events 配列を取り出す。形が想定と違えば、原因が分かるメッセージで例外にする。 */
export function parseGeminiEvents(res: GeminiResponse): unknown[] {
  const candidate = res.candidates?.[0];
  if (!candidate) {
    throw new Error(`Gemini応答に candidates がありません (promptFeedback=${JSON.stringify(res.promptFeedback ?? null)})`);
  }
  const text = (candidate.content?.parts ?? []).map((p) => p.text ?? '').join('');
  if (text === '') throw new Error(`Gemini応答に本文がありません (finishReason=${candidate.finishReason ?? 'unknown'})`);

  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch (err) {
    throw new Error(
      `Gemini応答のJSON解析に失敗: ${errorMessage(err)} (finishReason=${candidate.finishReason ?? 'unknown'}, 先頭200文字=${text.slice(0, 200)})`,
    );
  }
  const events = (parsed as { events?: unknown } | null)?.events;
  if (!Array.isArray(events)) throw new Error(`Gemini応答に events 配列がありません (先頭200文字=${text.slice(0, 200)})`);
  return events;
}

export interface GeminiOptions {
  apiKey: string;
  model: string;
  fetchImpl?: typeof fetch;
  sleep?: (ms: number) => Promise<void>;
  /** 連続する呼び出しの最小間隔。0 で無効。 */
  minIntervalMs?: number;
  /** 現在時刻(ミリ秒)。テスト用。 */
  nowMs?: () => number;
  /** この実行で許す呼び出し回数(リトライ含む)。超えたら QuotaExceededError('budget')。 */
  callLimit?: number;
}

/** Gemini REST (generateContent) の最小クライアント。calls は HTTPリクエスト数(リトライ含む)。 */
export class GeminiClient {
  calls = 0;
  /** この実行で許す呼び出し回数。収集側が「当日の残り枠」を設定する。 */
  callLimit: number;
  private readonly fetchImpl: typeof fetch;
  private readonly sleep: (ms: number) => Promise<void>;
  private readonly nowMs: () => number;
  private readonly minIntervalMs: number;
  private lastRequestAt: number | null = null;

  constructor(private readonly opts: GeminiOptions) {
    this.fetchImpl = opts.fetchImpl ?? fetch;
    this.sleep = opts.sleep ?? ((ms) => new Promise((r) => setTimeout(r, ms)));
    this.nowMs = opts.nowMs ?? (() => Date.now());
    this.minIntervalMs = opts.minIntervalMs ?? DEFAULT_MIN_INTERVAL_MS;
    this.callLimit = opts.callLimit ?? Number.POSITIVE_INFINITY;
  }

  /** 前回の呼び出しから minIntervalMs たつまで待つ。 */
  private async throttle(): Promise<void> {
    if (this.lastRequestAt !== null) {
      const wait = this.lastRequestAt + this.minIntervalMs - this.nowMs();
      if (wait > 0) await this.sleep(wait);
    }
    this.lastRequestAt = this.nowMs();
  }

  /**
   * 5xx は指数バックオフ(1秒, 2秒)で最大2回リトライ。それでも失敗なら CollectError('extract')。
   * 429 は再試行せず QuotaExceededError(日次上限なら daily、それ以外は rate)。呼び出し上限に達していれば budget。
   */
  async extractEvents(pageText: string, ctx: PromptContext): Promise<unknown[]> {
    if (!this.opts.apiKey) throw new CollectError('extract', 'GEMINI_API_KEY が未設定です');
    const body = JSON.stringify({
      contents: [{ role: 'user', parts: [{ text: buildPrompt(pageText, ctx) }] }],
      generationConfig: {
        temperature: 0,
        responseMimeType: 'application/json',
        responseSchema: EVENT_RESPONSE_SCHEMA,
      },
    });
    const url = `${ENDPOINT_BASE}/${encodeURIComponent(this.opts.model)}:generateContent`;

    for (let attempt = 0; ; attempt++) {
      if (this.calls >= this.callLimit) {
        throw new QuotaExceededError('budget', `1日の Gemini 呼び出し上限(${this.callLimit}回)に達したため、今回は処理しません`);
      }
      await this.throttle();
      this.calls++;
      let res: Response;
      try {
        res = await this.fetchImpl(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'x-goog-api-key': this.opts.apiKey },
          body,
          signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
        });
      } catch (err) {
        // 通信の失敗・時間切れは一時的なものとして、その回の最後に試し直す。
        throw new CollectError('extract', `Gemini呼び出しに失敗: ${errorMessage(err)}`, undefined, true);
      }

      if (res.ok) {
        try {
          return parseGeminiEvents((await res.json()) as GeminiResponse);
        } catch (err) {
          throw new CollectError('extract', errorMessage(err));
        }
      }
      const text = await res.text().catch(() => '');
      if (res.status === 429) {
        const q = parseQuotaError(text);
        const label = q.scope === 'daily' ? '1日あたりの上限' : '短時間の上限';
        const after = q.retryAfterSec === undefined ? '' : `(目安 ${q.retryAfterSec} 秒後に再開)`;
        throw new QuotaExceededError(q.scope, `Gemini の${label}に達しました${after}: ${q.detail}`, q.retryAfterSec);
      }
      if (isRetryable(res.status) && attempt < MAX_RETRIES) {
        await this.sleep(BASE_BACKOFF_MS * 2 ** attempt);
        continue;
      }
      const detail = text.slice(0, 300);
      // 5xx(混雑 503 など)は、すぐの再試行で通らなくても、少し後なら通ることがある。
      throw new CollectError('extract', `Gemini が HTTP ${res.status} を返しました: ${detail}`, res.status, isRetryable(res.status));
    }
  }
}

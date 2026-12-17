import { buildUserAgent, createPageFetcher, type FetchedPage } from './fetchPage.js';
import { createGeocoderFromEnv } from '../adapters/geocoderFromEnv.js';
import type { Geocoder } from './geocode.js';
import { DEFAULT_GEMINI_MODEL, DEFAULT_MIN_INTERVAL_MS, GeminiClient } from './gemini.js';
import type { PromptContext } from './geminiPrompt.js';

/**
 * 1日(JST)に許す Gemini 呼び出し回数の既定。無料枠の上限(2026-11 時点で1日20回/モデル)に少し余裕を残す。
 * 課金を有効にしたら GEMINI_DAILY_BUDGET で上げる。
 */
export const DEFAULT_DAILY_BUDGET = 18;
/** 1回の実行の最長時間。Lambda のタイムアウト(10分)の手前で止めて、残りを次回に回す。 */
export const DEFAULT_MAX_RUN_MS = 9 * 60 * 1000;

/** 収集処理が外部に出ていく部分。runCollection に渡す(差し替えれば外部通信なしで動かせる)。 */
export interface CollectServices {
  fetchPage(url: string): Promise<FetchedPage>;
  extract(pageText: string, ctx: PromptContext): Promise<unknown[]>;
  geocode: Geocoder;
  geminiCalls(): number;
  now(): Date;
  /** 1日(JST)に許す Gemini 呼び出し回数。 */
  dailyBudget: number;
  /** この実行で許す呼び出し回数を設定する(当日の残り枠)。 */
  setCallLimit(limit: number): void;
  /** 1回の実行の最長時間(ミリ秒)。 */
  maxRunMs: number;
  /** 待つ(試し直しの前など)。省略すると本当に待つ。テストでは待たずに返すものを渡す。 */
  sleep?(ms: number): Promise<void>;
}

function positiveInt(raw: string | undefined, fallback: number): number {
  const n = Number.parseInt(raw ?? '', 10);
  return Number.isFinite(n) && n >= 0 ? n : fallback;
}

export function createServices(env: NodeJS.ProcessEnv = process.env): CollectServices {
  const userAgent = buildUserAgent(env.OPERATOR_EMAIL ?? '');
  const gemini = new GeminiClient({
    apiKey: env.GEMINI_API_KEY ?? '',
    model: env.GEMINI_MODEL || DEFAULT_GEMINI_MODEL,
    minIntervalMs: positiveInt(env.GEMINI_MIN_INTERVAL_MS, DEFAULT_MIN_INTERVAL_MS),
  });
  return {
    fetchPage: createPageFetcher(userAgent),
    extract: (text, ctx) => gemini.extractEvents(text, ctx),
    geocode: createGeocoderFromEnv(env),
    geminiCalls: () => gemini.calls,
    now: () => new Date(),
    dailyBudget: positiveInt(env.GEMINI_DAILY_BUDGET, DEFAULT_DAILY_BUDGET),
    setCallLimit: (limit) => {
      gemini.callLimit = limit;
    },
    maxRunMs: DEFAULT_MAX_RUN_MS,
    sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  };
}

import type { CollectionFailure } from '../core/types.js';

/** サイト単位の失敗。stage と理由が collectionRuns.failures / sourceSites.lastResult に残る。 */
export class CollectError extends Error {
  constructor(
    readonly stage: CollectionFailure['stage'],
    message: string,
    /** 取得の失敗で、サーバーが返した HTTP ステータス(404 = ページが消えた、など)。 */
    readonly httpStatus?: number,
    /** 一時的な失敗(Gemini の混雑 503 など)。その回の最後に1回だけ試し直す。 */
    readonly temporary = false,
  ) {
    super(message);
    this.name = 'CollectError';
  }
}

/**
 * 呼び出し回数の上限に当たった。失敗ではなく「今回は処理せず次回に回す」合図。再試行はしない。
 * - daily  : Gemini が1日あたりの上限(PerDay)を返した。同じ日はもう呼べないので、実行全体を止める。
 * - budget : こちらで決めた1日の呼び出し上限(GEMINI_DAILY_BUDGET)に達した。実行全体を止める。
 * - rate   : 1分あたり等の短時間の上限。そのサイトだけ次回に回し、続行して様子を見る。
 */
export class QuotaExceededError extends Error {
  constructor(
    readonly scope: 'daily' | 'budget' | 'rate',
    message: string,
    readonly retryAfterSec?: number,
  ) {
    super(message);
    this.name = 'QuotaExceededError';
  }

  /** 同じ日のうちは何をしても通らない種類か。 */
  get blocksRun(): boolean {
    return this.scope !== 'rate';
  }
}

export function errorMessage(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

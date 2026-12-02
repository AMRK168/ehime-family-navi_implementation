// 実行環境に依存しない HTTP 入出力の型とヘルパ。

export interface ApiRequest {
  method: string;
  /** ステージ接頭辞を除いたパス。 */
  path: string;
  query: Record<string, string>;
  /** キーは小文字。 */
  headers: Record<string, string>;
  /** 生のボディ文字列。JSON の解釈は router が行う。 */
  body?: string;
  /** 認証済みユーザー。ローカルはトークン検証結果、Lambda は JWT の sub。 */
  userId?: string;
  /** リクエスト元のオリジン(ローカルのみ)。画像・アップロードURLの組み立てに使う。 */
  origin?: string;
  requestId?: string;
}

export interface ApiResponse {
  status: number;
  body: unknown;
  /** あれば JSON ではなくこの HTML をそのまま返す(共有リンクのプレビュー用ページ)。 */
  html?: string;
}

export function okHtml(html: string, status = 200): ApiResponse {
  return { status, body: null, html };
}

export type ErrorCode =
  | 'VALIDATION_ERROR'
  | 'UNAUTHORIZED'
  | 'FORBIDDEN'
  | 'NOT_FOUND'
  | 'CONFLICT'
  | 'DUPLICATE_RESERVATION'
  | 'RATE_LIMITED'
  | 'INTERNAL_ERROR';

export class ApiError extends Error {
  constructor(
    readonly code: ErrorCode,
    readonly status: number,
    message: string,
  ) {
    super(message);
    this.name = 'ApiError';
  }
}

export const badRequest = (message: string) => new ApiError('VALIDATION_ERROR', 400, message);
export const unauthorized = (message = '認証が必要です') => new ApiError('UNAUTHORIZED', 401, message);
export const forbidden = (message = 'この操作はできません') => new ApiError('FORBIDDEN', 403, message);
export const notFound = (message = '見つかりませんでした') => new ApiError('NOT_FOUND', 404, message);
export const conflict = (message: string) => new ApiError('CONFLICT', 409, message);

export function ok(data: unknown, status = 200): ApiResponse {
  return { status, body: { data } };
}

export function okPage(data: unknown[], nextCursor: string | null, hasMore: boolean): ApiResponse {
  return { status: 200, body: { data, pagination: { nextCursor, hasMore } } };
}

export function fail(code: ErrorCode, status: number, message: string): ApiResponse {
  return { status, body: { error: { code, message } } };
}

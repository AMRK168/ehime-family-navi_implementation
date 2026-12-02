/**
 * イベントソース管理API サービスモジュール（Platform Admin版）
 * Cognito USER_PASSWORD_AUTH フローで IdToken を取得し、
 * event_sources 管理APIとの通信を担当する。
 *
 * shokokai-admin版を拡張し、テナントフィルタ・オーバーライド・再判定・一括操作に対応。
 */

import type {
  EventSource,
  EventSourceFormData,
  TestScrapeResult,
  ValidationResult,
  BulkToggleResult,
} from '../types/eventSource';

// ─── 環境変数 ───

const API_BASE_URL = import.meta.env.VITE_API_BASE_URL || '';
const COGNITO_REGION = import.meta.env.VITE_COGNITO_REGION || 'ap-northeast-1';
const COGNITO_CLIENT_ID = import.meta.env.VITE_COGNITO_CLIENT_ID || '';
const LOGIN_EMAIL = import.meta.env.VITE_LOGIN_EMAIL || '';
const LOGIN_PASSWORD = import.meta.env.VITE_LOGIN_PASSWORD || '';

// ─── トークンキャッシュ（モジュールレベル） ───

let cachedIdToken: string | null = null;
let tokenExpiry = 0;

// ─── 認証 ───

/**
 * Cognito USER_PASSWORD_AUTH フローで IdToken を取得する。
 * 有効なキャッシュがあればそのまま返す。
 */
async function getIdToken(): Promise<string> {
  if (cachedIdToken && Date.now() < tokenExpiry) {
    return cachedIdToken;
  }

  const cognitoUrl = `https://cognito-idp.${COGNITO_REGION}.amazonaws.com/`;

  const response = await fetch(cognitoUrl, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-amz-json-1.1',
      'X-Amz-Target': 'AWSCognitoIdentityProviderService.InitiateAuth',
    },
    body: JSON.stringify({
      AuthFlow: 'USER_PASSWORD_AUTH',
      ClientId: COGNITO_CLIENT_ID,
      AuthParameters: {
        USERNAME: LOGIN_EMAIL,
        PASSWORD: LOGIN_PASSWORD,
      },
    }),
  });

  if (!response.ok) {
    const errBody = await response.text();
    throw new Error(`Cognito auth failed: ${response.status} ${errBody}`);
  }

  const data = await response.json();
  cachedIdToken = data.AuthenticationResult.IdToken;
  // トークンの有効期限を50分後に設定（実際は60分だが余裕を持たせる）
  tokenExpiry = Date.now() + 50 * 60 * 1000;

  return cachedIdToken!;
}

// ─── API リクエストヘルパー ───

interface ApiError extends Error {
  status: number;
  code?: string;
}

/**
 * 認証付きAPIリクエストを実行する汎用ヘルパー。
 * エラー時はstatus/code付きのErrorをthrowする。
 */
async function apiRequest<T>(
  method: string,
  path: string,
  body?: unknown,
  options?: { timeout?: number }
): Promise<T> {
  const token = await getIdToken();

  const fetchOptions: RequestInit = {
    method,
    headers: {
      'Authorization': token,
      'Content-Type': 'application/json',
    },
  };

  if (body !== undefined) {
    fetchOptions.body = JSON.stringify(body);
  }

  // AbortController でタイムアウト制御
  if (options?.timeout) {
    const controller = new AbortController();
    fetchOptions.signal = controller.signal;
    setTimeout(() => controller.abort(), options.timeout);
  }

  let response: Response;
  try {
    response = await fetch(`${API_BASE_URL}${path}`, fetchOptions);
  } catch (err: unknown) {
    if (err instanceof DOMException && err.name === 'AbortError') {
      const timeoutErr = new Error('リクエストがタイムアウトしました') as ApiError;
      timeoutErr.status = 504;
      throw timeoutErr;
    }
    throw err;
  }

  if (!response.ok) {
    const errorBody = await response.json().catch(() => ({}));
    const apiErr = new Error(
      errorBody?.error?.message || errorBody?.message || `API ${method} ${path} failed: ${response.status}`
    ) as ApiError;
    apiErr.status = response.status;
    apiErr.code = errorBody?.error?.code;
    throw apiErr;
  }

  // DELETE は空レスポンスの場合がある
  if (response.status === 204 || response.headers.get('content-length') === '0') {
    return undefined as T;
  }

  return response.json();
}

// ─── エクスポート関数 ───

/**
 * イベントソースを取得する（テナントフィルタ対応）
 * @param tenantId - 指定時はそのテナントのソースのみ取得
 */
export async function fetchEventSources(tenantId?: string): Promise<EventSource[]> {
  const queryParam = tenantId ? `?tenant_id=${encodeURIComponent(tenantId)}` : '';
  const data = await apiRequest<{ sources: EventSource[] }>('GET', `/admin/event-sources${queryParam}`);
  return data.sources;
}

/**
 * 全ソースからDISTINCTなテナントID一覧を取得する
 */
export async function fetchTenantList(): Promise<string[]> {
  const data = await apiRequest<{ sources: EventSource[] }>('GET', '/admin/event-sources');
  const tenantIds = [...new Set(data.sources.map((s) => s.tenant_id))];
  return tenantIds.sort();
}

/**
 * イベントソースを新規作成する
 */
export async function createEventSource(data: EventSourceFormData): Promise<EventSource> {
  const result = await apiRequest<{ source: EventSource }>('POST', '/admin/event-sources', data);
  return result.source;
}

/**
 * イベントソースを更新する
 */
export async function updateEventSource(id: string, data: EventSourceFormData): Promise<EventSource> {
  const result = await apiRequest<{ source: EventSource }>('PUT', `/admin/event-sources/${id}`, data);
  return result.source;
}

/**
 * イベントソースを削除する
 */
export async function deleteEventSource(id: string): Promise<void> {
  await apiRequest<void>('DELETE', `/admin/event-sources/${id}`);
}

/**
 * イベントソースの有効/無効を切り替える
 */
export async function toggleEventSource(id: string): Promise<EventSource> {
  const result = await apiRequest<{ source: EventSource }>('PUT', `/admin/event-sources/${id}/toggle`);
  return result.source;
}

/**
 * 即時AI判定を実行する（35秒タイムアウト）
 */
export async function triggerValidation(id: string): Promise<ValidationResult> {
  const data = await apiRequest<{ decision: ValidationResult['decision']; reason: string | null }>(
    'POST',
    `/admin/event-sources/${id}/validate`,
    undefined,
    { timeout: 35000 }
  );
  return { decision: data.decision, reason: data.reason };
}

/**
 * テストスクレイプを実行する（35秒タイムアウト）
 */
export async function triggerTestScrape(id: string): Promise<TestScrapeResult> {
  const data = await apiRequest<{ totalCandidates: number; passedFilters: number; sampleEvents: string[] }>(
    'POST',
    `/admin/event-sources/${id}/test-scrape`,
    undefined,
    { timeout: 35000 }
  );
  return {
    totalCandidates: data.totalCandidates,
    passedFilters: data.passedFilters,
    sampleEvents: data.sampleEvents,
  };
}

/**
 * AI判定を上書きし、rejectedソースを強制的にactiveにする
 */
export async function overrideEventSource(id: string): Promise<EventSource> {
  const result = await apiRequest<{ source: EventSource }>(
    'POST',
    `/admin/event-sources/${id}/override`
  );
  return result.source;
}

/**
 * rejectedソースに対してAI再判定を実行する（35秒タイムアウト）
 */
export async function revalidateEventSource(id: string): Promise<ValidationResult> {
  const data = await apiRequest<{ decision: ValidationResult['decision']; reason: string | null }>(
    'POST',
    `/admin/event-sources/${id}/revalidate`,
    undefined,
    { timeout: 35000 }
  );
  return { decision: data.decision, reason: data.reason };
}

/**
 * 複数ソースを一括で有効化/無効化する
 */
export async function bulkToggle(sourceIds: string[], isActive: boolean): Promise<BulkToggleResult> {
  const data = await apiRequest<BulkToggleResult>(
    'POST',
    '/admin/event-sources/bulk-toggle',
    { source_ids: sourceIds, is_active: isActive }
  );
  return data;
}

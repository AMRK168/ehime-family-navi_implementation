/**
 * Lambda認可ミドルウェア（参照実装）
 *
 * 【目的】
 * 全APIリクエストに対し、CognitoトークンのtennantIDとリクエスト対象データの
 * tenantIDを照合し、越境アクセスを物理的に遮断する。
 *
 * 【本番実装時】
 * - AWS Lambda + API Gateway Authorizer として配備
 * - フロントエンドのガードはUXのみ。このミドルウェアがセキュリティの本体
 *
 * 以下は参照用の擬似実装（TypeScript）
 */

interface CognitoClaims {
  sub: string;                    // ユーザーID
  'custom:tenant_id': string;    // 所属テナントID（本人変更不可）
  'custom:role': string;         // 権限レベル
  'custom:organization_name': string;
}

interface AuthResult {
  allowed: boolean;
  tenantId: string | null;       // null = 全テナントアクセス可（Super Admin）
  reason?: string;
}

/**
 * テナント認可チェック
 * - Super Admin / Platform Admin → 全テナントアクセス可
 * - Tenant Admin / Operator / SIer → 自テナントのみ
 */
export function authorizeTenantAccess(
  claims: CognitoClaims,
  requestedTenantId: string
): AuthResult {
  const userTenantId = claims['custom:tenant_id'];
  const userRole = claims['custom:role'];

  // Level 1/2: 全テナントアクセス可
  if (userRole === 'super_admin' || userRole === 'platform_admin') {
    return { allowed: true, tenantId: null };
  }

  // Level 3/4/5: 自テナントのみ
  if (requestedTenantId !== userTenantId) {
    return {
      allowed: false,
      tenantId: userTenantId,
      reason: `TENANT_MISMATCH: ${userRole}(${userTenantId}) attempted access to ${requestedTenantId}`,
    };
  }

  return { allowed: true, tenantId: userTenantId };
}

/**
 * SQLクエリ条件にテナントIDを強制付与
 * アプリケーション層のバグで全テナントスキャンが走ることを防止
 */
export function enforceTenantFilter(
  claims: CognitoClaims,
  queryParams: Record<string, unknown>
): Record<string, unknown> {
  const userRole = claims['custom:role'];

  // Super Admin / Platform Admin はフィルタなし（全テナント閲覧可）
  if (userRole === 'super_admin' || userRole === 'platform_admin') {
    return queryParams;
  }

  // それ以外は強制的にtenant_idをWHERE条件に追加
  return {
    ...queryParams,
    tenantFilter: `tenant_id = $1`,
    tenantFilterValue: claims['custom:tenant_id'],
  };
}

/**
 * 監査ログ記録（テナント越境試行時）
 */
export function logTenantViolation(
  claims: CognitoClaims,
  requestedTenantId: string,
  action: string,
  ipAddress: string
): void {
  const logEntry = {
    timestamp: new Date().toISOString(),
    userId: claims.sub,
    userTenantId: claims['custom:tenant_id'],
    requestedTenantId,
    action,
    ipAddress,
    severity: 'SECURITY_VIOLATION',
  };

  // 本番: CloudWatch Logs + SNSアラート + RDS PostgreSQL監査テーブル
  console.error('[SECURITY] Tenant violation detected:', JSON.stringify(logEntry));
}

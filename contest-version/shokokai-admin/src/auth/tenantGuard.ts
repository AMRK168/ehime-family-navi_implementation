/**
 * テナント分離ガード（フロントエンド側）
 *
 * 【設計原則】
 * - フロントエンドのガードは「UXのため」であり、セキュリティの本体ではない
 * - セキュリティの本体はLambda認可ミドルウェア + RDS PostgreSQL tenant_idによる物理分離
 * - フロントエンドは「見せない」だけ。バイパスされても、API側で403が返る
 *
 * 【本番実装時】
 * - Cognitoから取得したJWTの `custom:tenant_id` をここに設定する
 * - 現在はモック値（tenant_ehime）をハードコードしている
 */

/** 現在ログイン中の職員のテナントID（本番ではCognito JWTから取得） */
export const CURRENT_TENANT_ID = 'tenant_ehime';

/** 現在ログイン中の職員の権限レベル */
export const CURRENT_ROLE: 'tenant_admin' | 'operator' = 'tenant_admin';

/** 現在ログイン中の職員の組織名 */
export const CURRENT_ORGANIZATION = '愛媛県商工会連合会';

/**
 * データをテナントIDでフィルタする
 * 自テナントのデータのみを返す
 */
export function filterByTenant<T extends { tenantId?: string }>(data: T[]): T[] {
  return data.filter((item) => !item.tenantId || item.tenantId === CURRENT_TENANT_ID);
}

/**
 * テナント越境チェック
 * 指定されたテナントIDが自テナントと一致するか確認
 * @returns true: アクセス許可 / false: アクセス拒否
 */
export function canAccessTenant(targetTenantId: string): boolean {
  return targetTenantId === CURRENT_TENANT_ID;
}

/**
 * 操作がテナント越境する場合のエラーメッセージ
 */
export const TENANT_MISMATCH_ERROR = '他エリアのデータにはアクセスできません。自分のエリアのデータのみ操作可能です。';

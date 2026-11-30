export interface GuestSession {
  userId: string;
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
}

export interface RefreshedSession {
  userId: string;
  accessToken: string;
  expiresIn: number;
}

/** ゲスト発行とトークン更新。トークンの検証は実行環境側(API Gateway / ローカルサーバー)が行う。 */
export interface AuthProvider {
  issueGuest(): Promise<GuestSession>;
  /** refreshToken が無効なら 401 UNAUTHORIZED の ApiError を投げる。 */
  refresh(refreshToken: string): Promise<RefreshedSession>;
}

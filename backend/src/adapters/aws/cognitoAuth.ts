import { randomBytes, randomUUID } from 'node:crypto';
import {
  AdminCreateUserCommand, AdminInitiateAuthCommand, AdminSetUserPasswordCommand,
  CognitoIdentityProviderClient, type AuthenticationResultType,
} from '@aws-sdk/client-cognito-identity-provider';
import { unauthorized } from '../../core/http.js';
import type { AuthProvider, GuestSession, RefreshedSession } from '../../ports/auth.js';

const DEFAULT_EXPIRES_IN = 3600;

/** 大文字・小文字・数字・記号を必ず含むランダムパスワード。保存はしない。 */
function randomStrongPassword(): string {
  return `Aa1!${randomBytes(24).toString('base64url')}`;
}

/** JWT の payload から sub を読む。Cognito が返したトークンなので署名検証はしない。 */
function subOf(jwt: string): string {
  const payload = jwt.split('.')[1];
  if (!payload) throw new Error('Cognito のトークン形式が不正です');
  const sub = (JSON.parse(Buffer.from(payload, 'base64url').toString('utf8')) as { sub?: string }).sub;
  if (!sub) throw new Error('トークンに sub がありません');
  return sub;
}

function requireTokens(result: AuthenticationResultType | undefined): AuthenticationResultType & { AccessToken: string } {
  if (!result?.AccessToken) throw new Error('Cognito が認証結果を返しませんでした');
  return result as AuthenticationResultType & { AccessToken: string };
}

export class CognitoAuth implements AuthProvider {
  constructor(
    private readonly userPoolId: string,
    private readonly clientId: string,
    private readonly client = new CognitoIdentityProviderClient({}),
  ) {}

  /** AdminCreateUser(メール送信なし) → 恒久パスワード設定 → ADMIN_USER_PASSWORD_AUTH。 */
  async issueGuest(): Promise<GuestSession> {
    const username = `guest-${randomUUID()}`;
    const password = randomStrongPassword();
    const created = await this.client.send(new AdminCreateUserCommand({
      UserPoolId: this.userPoolId,
      Username: username,
      MessageAction: 'SUPPRESS',
    }));
    await this.client.send(new AdminSetUserPasswordCommand({
      UserPoolId: this.userPoolId,
      Username: username,
      Password: password,
      Permanent: true,
    }));
    const auth = await this.client.send(new AdminInitiateAuthCommand({
      UserPoolId: this.userPoolId,
      ClientId: this.clientId,
      AuthFlow: 'ADMIN_USER_PASSWORD_AUTH',
      AuthParameters: { USERNAME: username, PASSWORD: password },
    }));
    const tokens = requireTokens(auth.AuthenticationResult);
    const userId = created.User?.Attributes?.find((a) => a.Name === 'sub')?.Value ?? subOf(tokens.AccessToken);
    if (!tokens.RefreshToken) throw new Error('Cognito が refreshToken を返しませんでした');
    return {
      userId,
      accessToken: tokens.AccessToken,
      refreshToken: tokens.RefreshToken,
      expiresIn: tokens.ExpiresIn ?? DEFAULT_EXPIRES_IN,
    };
  }

  async refresh(refreshToken: string): Promise<RefreshedSession> {
    try {
      const res = await this.client.send(new AdminInitiateAuthCommand({
        UserPoolId: this.userPoolId,
        ClientId: this.clientId,
        AuthFlow: 'REFRESH_TOKEN_AUTH',
        AuthParameters: { REFRESH_TOKEN: refreshToken },
      }));
      const tokens = requireTokens(res.AuthenticationResult);
      return {
        userId: subOf(tokens.AccessToken),
        accessToken: tokens.AccessToken,
        expiresIn: tokens.ExpiresIn ?? DEFAULT_EXPIRES_IN,
      };
    } catch (err) {
      if (err instanceof Error && err.name === 'NotAuthorizedException') throw unauthorized('リフレッシュトークンが無効です');
      throw err;
    }
  }
}

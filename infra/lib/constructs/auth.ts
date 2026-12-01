import { Duration, RemovalPolicy } from 'aws-cdk-lib';
import * as cognito from 'aws-cdk-lib/aws-cognito';
import { Construct } from 'constructs';

export interface AuthProps {
  removalPolicy: RemovalPolicy;
}

/**
 * ゲスト用の Cognito。利用者は backend が AdminCreateUser で作る(`guest-<uuid>`)ので、
 * セルフサインアップは無効。クライアントにシークレットは持たせない(モバイルアプリ向け。
 * トークン発行は backend が AdminInitiateAuth で行う)。
 */
export class GuestAuth extends Construct {
  public readonly userPool: cognito.UserPool;
  public readonly userPoolClient: cognito.UserPoolClient;

  constructor(scope: Construct, id: string, props: AuthProps) {
    super(scope, id);

    this.userPool = new cognito.UserPool(this, 'UserPool', {
      userPoolName: 'ehime-navi-v2-guests',
      selfSignUpEnabled: false,
      signInAliases: { username: true },
      // 個人情報(メール・電話)は持たない。属性を必須にしない。
      standardAttributes: {},
      autoVerify: {},
      mfa: cognito.Mfa.OFF,
      accountRecovery: cognito.AccountRecovery.NONE,
      // backend が生成するパスワード(大小英数字+記号の32文字超)を満たす強度。
      passwordPolicy: {
        minLength: 12,
        requireLowercase: true,
        requireUppercase: true,
        requireDigits: true,
        requireSymbols: true,
      },
      // Lite プラン: パスワード認証だけで足りる。Essentials/Plus より MAU 単価が安い。
      featurePlan: cognito.FeaturePlan.LITE,
      removalPolicy: props.removalPolicy,
    });

    this.userPoolClient = this.userPool.addClient('AppClient', {
      userPoolClientName: 'ehime-navi-v2-app',
      generateSecret: false,
      // Hosted UI / OAuth は使わない(CDK 既定だと implicit+code と callback URL が付くため明示的に無効化)。
      disableOAuth: true,
      // ALLOW_ADMIN_USER_PASSWORD_AUTH。ALLOW_REFRESH_TOKEN_AUTH は CDK が自動で付ける(synth で確認)。
      authFlows: { adminUserPassword: true },
      accessTokenValidity: Duration.hours(1),
      idTokenValidity: Duration.hours(1),
      // 30日だと、初回から30日たつと更新できず別のゲストとして再発行され、家族構成や予約が見えなくなる(使っても延びない)。
      // 実験期間(約6か月)を覆う365日にする。漏れた場合の影響は匿名ゲスト1人分に限られる。
      refreshTokenValidity: Duration.days(365),
      preventUserExistenceErrors: true,
      enableTokenRevocation: true,
    });
  }
}

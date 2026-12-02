import { Duration, Stack } from 'aws-cdk-lib';
import * as apigw from 'aws-cdk-lib/aws-apigatewayv2';
import { HttpUserPoolAuthorizer } from 'aws-cdk-lib/aws-apigatewayv2-authorizers';
import { HttpLambdaIntegration } from 'aws-cdk-lib/aws-apigatewayv2-integrations';
import type * as cognito from 'aws-cdk-lib/aws-cognito';
import type * as lambda from 'aws-cdk-lib/aws-lambda';
import { Construct } from 'constructs';
import { STAGE_NAME } from '../config';

export interface HttpApiProps {
  apiFunction: lambda.IFunction;
  userPool: cognito.IUserPool;
  userPoolClient: cognito.IUserPoolClient;
}

/** 実験規模(数百〜数千人)向けの上限。超過分は API Gateway が 429 で弾く。 */
const THROTTLE_RATE_LIMIT = 20;
const THROTTLE_BURST_LIMIT = 40;

/**
 * HTTP API + Cognito JWT Authorizer。
 * - 既定は JWT 必須(issuer = ユーザープール、audience = アプリのクライアントID)。
 * - `/auth/{proxy+}` と `/admin/{proxy+}` は Authorizer なし(admin は backend が X-Admin-Key で検証)。
 * - 残りは `ANY /{proxy+}` を backend の router に丸投げする。HTTP API は最も具体的なルートを優先するため、
 *   `/auth/*` `/admin/*` が catch-all より先に評価される想定(実環境での確認は未実施)。
 * ブラウザ版アプリ(別オリジン)から呼ばれるため CORS を許可する。認証は Authorization ヘッダ(Cookie 不使用)なのでオリジンは * でよい。
 * 運営API(/admin/*)の保護は X-Admin-Key で行い、そのヘッダは CORS 許可に含めない(ブラウザ版アプリからは呼ばない)。
 */
export class BackendHttpApi extends Construct {
  public readonly api: apigw.HttpApi;
  public readonly stage: apigw.HttpStage;
  /** ステージ名(prod)込みの URL。末尾スラッシュなし。 */
  public readonly apiUrl: string;
  /** API のドメイン(ステージなし)。CloudFront の中継先に使う。 */
  public readonly apiDomain: string;

  constructor(scope: Construct, id: string, props: HttpApiProps) {
    super(scope, id);

    const authorizer = new HttpUserPoolAuthorizer('CognitoJwt', props.userPool, {
      userPoolClients: [props.userPoolClient],
      authorizerName: 'ehime-navi-v2-cognito-jwt',
    });

    this.api = new apigw.HttpApi(this, 'Api', {
      apiName: 'ehime-navi-v2',
      description: 'えひめファミリーナビ v2 API',
      createDefaultStage: false,
      defaultAuthorizer: authorizer,
      corsPreflight: {
        allowOrigins: ['*'],
        allowMethods: [apigw.CorsHttpMethod.ANY],
        allowHeaders: ['Authorization', 'Content-Type', 'X-Lister-Code'],
        maxAge: Duration.hours(1),
      },
    });

    const integration = new HttpLambdaIntegration('ApiLambda', props.apiFunction);
    const publicRoutes: Array<[string, string]> = [
      ['AuthRoute', '/auth/{proxy+}'],
      ['AdminRoute', '/admin/{proxy+}'],
      // 共有リンクのプレビュー用ページ(LINE などがログインなしで読みに来る)。CloudFront の /e/* から中継される。
      ['SharePageRoute', '/e/{proxy+}'],
    ];
    for (const [routeId, path] of publicRoutes) {
      new apigw.HttpRoute(this, routeId, {
        httpApi: this.api,
        routeKey: apigw.HttpRouteKey.with(path, apigw.HttpMethod.ANY),
        integration,
        authorizer: new apigw.HttpNoneAuthorizer(),
      });
    }
    // CORS プリフライト(OPTIONS)は認証なしで通す。ANY /{proxy+} の JWT 認証にかかると 401 になり、
    // ブラウザが本来のリクエストを送らない(2026-12-01 の初回デプロイで確認)。Lambda が 204 を返す。
    new apigw.HttpRoute(this, 'PreflightRoute', {
      httpApi: this.api,
      routeKey: apigw.HttpRouteKey.with('/{proxy+}', apigw.HttpMethod.OPTIONS),
      integration,
      authorizer: new apigw.HttpNoneAuthorizer(),
    });
    new apigw.HttpRoute(this, 'CatchAllRoute', {
      httpApi: this.api,
      routeKey: apigw.HttpRouteKey.with('/{proxy+}', apigw.HttpMethod.ANY),
      integration,
      // authorizer を省略 = HttpApi の defaultAuthorizer(JWT)が適用される。
    });

    this.stage = new apigw.HttpStage(this, 'ProdStage', {
      httpApi: this.api,
      stageName: STAGE_NAME,
      autoDeploy: true,
      throttle: { rateLimit: THROTTLE_RATE_LIMIT, burstLimit: THROTTLE_BURST_LIMIT },
    });
    this.apiUrl = this.stage.url.replace(/\/+$/, '');
    this.apiDomain = `${this.api.apiId}.execute-api.${Stack.of(this).region}.amazonaws.com`;
  }
}

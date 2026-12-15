import { existsSync } from 'node:fs';
import * as path from 'node:path';
import { Duration, RemovalPolicy } from 'aws-cdk-lib';
import * as cloudfront from 'aws-cdk-lib/aws-cloudfront';
import * as origins from 'aws-cdk-lib/aws-cloudfront-origins';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as s3deploy from 'aws-cdk-lib/aws-s3-deployment';
import { Construct } from 'constructs';

/** `flutter build web` の出力先。 */
export const WEB_BUILD_DIR = path.resolve(__dirname, '..', '..', '..', 'app', 'build', 'web');

export interface WebHostingProps {
  /** ブラウザ用の Google Maps JavaScript API キー。未指定なら地図は案内文になる。 */
  mapsApiKey?: string;
  /** 共有リンク(/e/*)の中継先 API。ドメインはステージなし、stage は `prod` など。 */
  shareApi?: { domain: string; stage: string };
}

/** 配信する config.js の中身(app/web/config.example.js と同じ形)。キーは JSON 文字列として埋め込む。 */
export function renderWebConfig(mapsApiKey: string | undefined): string {
  return `window.EHIME_CONFIG = ${JSON.stringify({ mapsApiKey: mapsApiKey ?? '' })};\n`;
}

/**
 * ブラウザ版アプリ(Flutter Web)の静的配信。S3(非公開)+ CloudFront(OAC)。
 * `app/build/web` があればデプロイ時に一緒にアップロードする。無ければ配信元だけ作る。
 * Flutter Web は既定でハッシュ形式のURLなので、SPA 用の書き換えは不要(404 は index.html に寄せる)。
 */
export class WebHosting extends Construct {
  public readonly bucket: s3.Bucket;
  public readonly distribution: cloudfront.Distribution;
  /** アプリを開くURL(末尾スラッシュなし)。 */
  public readonly siteUrl: string;
  /** `app/build/web` を一緒にデプロイするか。 */
  public readonly deploysBuild: boolean;

  constructor(scope: Construct, id: string, props: WebHostingProps = {}) {
    super(scope, id);
    this.bucket = new s3.Bucket(this, 'Bucket', {
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      enforceSSL: true,
      objectOwnership: s3.ObjectOwnership.BUCKET_OWNER_ENFORCED,
      // アプリ本体は build から再生成できるので、画像・データと違い常に削除可能にする。
      removalPolicy: RemovalPolicy.DESTROY,
      autoDeleteObjects: true,
    });

    this.distribution = new cloudfront.Distribution(this, 'Cdn', {
      comment: 'ehime-navi-v2 web app',
      defaultRootObject: 'index.html',
      defaultBehavior: {
        origin: origins.S3BucketOrigin.withOriginAccessControl(this.bucket),
        viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
        allowedMethods: cloudfront.AllowedMethods.ALLOW_GET_HEAD,
        cachePolicy: cloudfront.CachePolicy.CACHING_OPTIMIZED,
        compress: true,
      },
      // 共有リンク(/e/{eventId})は API に中継し、イベントごとの og タグ付きページを返す(backend の sharePage)。
      // アプリと同じドメインのURLにするため、別ドメインの API を直接共有しない。5分キャッシュ、クエリ・Cookie は渡さない。
      additionalBehaviors: props.shareApi
        ? {
          '/e/*': {
            origin: new origins.HttpOrigin(props.shareApi.domain, {
              originPath: `/${props.shareApi.stage}`,
              protocolPolicy: cloudfront.OriginProtocolPolicy.HTTPS_ONLY,
            }),
            viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
            allowedMethods: cloudfront.AllowedMethods.ALLOW_GET_HEAD,
            cachePolicy: new cloudfront.CachePolicy(this, 'SharePageCache', {
              comment: 'ehime-navi-v2 share pages',
              minTtl: Duration.seconds(0),
              defaultTtl: Duration.minutes(5),
              maxTtl: Duration.hours(1),
            }),
            compress: true,
          },
        }
        : undefined,
      errorResponses: [
        { httpStatus: 403, responseHttpStatus: 200, responsePagePath: '/index.html' },
        { httpStatus: 404, responseHttpStatus: 200, responsePagePath: '/index.html' },
      ],
      priceClass: cloudfront.PriceClass.PRICE_CLASS_200,
      httpVersion: cloudfront.HttpVersion.HTTP2_AND_3,
    });

    this.deploysBuild = existsSync(path.join(WEB_BUILD_DIR, 'index.html'));
    if (this.deploysBuild) {
      new s3deploy.BucketDeployment(this, 'Deploy', {
        // build に入っているローカル用の config.js(開発者のキー入り)は配信せず、デプロイ時の値で作り直す。
        sources: [
          s3deploy.Source.asset(WEB_BUILD_DIR, { exclude: ['config.js'] }),
          s3deploy.Source.data('config.js', renderWebConfig(props.mapsApiKey)),
        ],
        destinationBucket: this.bucket,
        distribution: this.distribution,
        distributionPaths: ['/*'],
        // Cache-Control が無いと、ブラウザが古い main.dart.js を推測で使い続け、デプロイしても画面が変わらなかった(2026-12-15)。
        // 毎回サーバーに確かめさせる(変わっていなければ ETag で 304 になり、ダウンロードは発生しない)。
        cacheControl: [s3deploy.CacheControl.noCache()],
      });
    }

    this.siteUrl = `https://${this.distribution.distributionDomainName}`;
  }
}

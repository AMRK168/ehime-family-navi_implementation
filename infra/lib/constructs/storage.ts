import { RemovalPolicy } from 'aws-cdk-lib';
import * as cloudfront from 'aws-cdk-lib/aws-cloudfront';
import * as origins from 'aws-cdk-lib/aws-cloudfront-origins';
import * as s3 from 'aws-cdk-lib/aws-s3';
import { Construct } from 'constructs';

export interface StorageProps {
  removalPolicy: RemovalPolicy;
}

/**
 * 画像置き場。S3 は非公開で、閲覧は CloudFront(OAC)経由のみ。
 * 書き込みは backend が発行した署名付きURLへのアプリからの直接 PUT(uploads/<uuid>.<ext>)。
 * 未承認画像の自動削除(ライフサイクル)は設けない(要件で不要)。
 */
export class ImageStorage extends Construct {
  public readonly bucket: s3.Bucket;
  public readonly distribution: cloudfront.Distribution;
  /** `imageUrl = assetBaseUrl + "/" + imageKey` の assetBaseUrl(末尾スラッシュなし)。 */
  public readonly assetBaseUrl: string;

  constructor(scope: Construct, id: string, props: StorageProps) {
    super(scope, id);
    const destroy = props.removalPolicy === RemovalPolicy.DESTROY;

    this.bucket = new s3.Bucket(this, 'Bucket', {
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      enforceSSL: true,
      objectOwnership: s3.ObjectOwnership.BUCKET_OWNER_ENFORCED,
      removalPolicy: props.removalPolicy,
      // DESTROY のときだけ中身も消す(空でないバケットは削除できないため)。RETAIN では使えない。
      autoDeleteObjects: destroy,
      // ブラウザ版アプリからの署名付きURL直接 PUT 用。PUT/GET/HEAD と Content-Type を許可する(オリジンは *)。
      cors: [{
        allowedMethods: [s3.HttpMethods.PUT, s3.HttpMethods.GET, s3.HttpMethods.HEAD],
        allowedOrigins: ['*'],
        allowedHeaders: ['Content-Type'],
      }],
    });

    this.distribution = new cloudfront.Distribution(this, 'Cdn', {
      comment: 'ehime-navi-v2 images',
      defaultBehavior: {
        // OAC を作り、バケットポリシーに CloudFront(この distribution)からの GetObject だけを許可する。
        origin: origins.S3BucketOrigin.withOriginAccessControl(this.bucket),
        viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
        allowedMethods: cloudfront.AllowedMethods.ALLOW_GET_HEAD,
        cachePolicy: cloudfront.CachePolicy.CACHING_OPTIMIZED,
        // ブラウザ版アプリ(別オリジン)が画像を読み込めるよう CORS ヘッダを付ける。
        responseHeadersPolicy: cloudfront.ResponseHeadersPolicy.CORS_ALLOW_ALL_ORIGINS,
        compress: true,
      },
      // 日本を含む最小の価格クラス(100 は日本を含まない)。
      priceClass: cloudfront.PriceClass.PRICE_CLASS_200,
      httpVersion: cloudfront.HttpVersion.HTTP2_AND_3,
    });

    this.assetBaseUrl = `https://${this.distribution.distributionDomainName}`;
  }
}

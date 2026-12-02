import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'api_client.dart';

/// ファイルバリデーションに失敗した場合の例外
///
/// Requirements 12.2: ファイルサイズ（10MB上限）またはフォーマット（JPEG, PNG, GIF, WebP）
/// のバリデーションに失敗した場合、ネットワークリクエスト前に拒否し理由を明示する。
class FileValidationException implements Exception {
  /// バリデーション失敗の具体的な理由
  final String reason;

  const FileValidationException({required this.reason});

  @override
  String toString() => 'FileValidationException(reason: $reason)';
}

/// ファイルアップロード結果
class FileUploadResult {
  /// CloudFront CDN経由でアクセス可能なファイルURL
  final String url;

  /// S3上のファイルキー
  final String s3Key;

  const FileUploadResult({
    required this.url,
    required this.s3Key,
  });
}

/// AWS S3へのファイルアップロードを管理するサービス
///
/// Requirements 12.1: Pre-signed URLを取得し、S3に直接アップロードする（有効期限15分）。
/// Requirements 12.2: ファイルサイズ（10MB上限）とフォーマット（JPEG, PNG, GIF, WebP）の
///   バリデーションをネットワークリクエスト前に実行する。
/// Requirements 12.3: CloudFront CDN経由でキャッシュ配信（TTL 24時間）。
/// Requirements 12.4: アップロード失敗時に最大3回リトライ（指数バックオフ 1s, 2s, 4s）。
/// Requirements 12.5: 全リトライ失敗時はエラーメッセージを返し、ファイルを保持する。
/// Requirements 12.6: S3パスパターン {entity_type}/{year}/{month}/{file_id}.{extension}。
class AwsFileUploadService {
  final ApiClient _client;
  final Dio _uploadDio;

  /// 最大ファイルサイズ: 画像10MB
  static const int maxFileSizeBytes = 10 * 1024 * 1024;

  /// 最大動画ファイルサイズ: 100MB
  static const int maxVideoFileSizeBytes = 100 * 1024 * 1024;

  /// 許可されるファイル拡張子とMIMEタイプのマッピング（画像＋動画）
  static const Map<String, String> allowedFormats = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
  };

  /// 動画拡張子一覧
  static const Set<String> _videoExtensions = {'mp4', 'mov'};

  /// アップロードリトライ最大回数
  static const int maxUploadRetries = 3;

  /// リトライ基本遅延（指数バックオフの起点: 1s, 2s, 4s）
  static const Duration retryBaseDelay = Duration(seconds: 1);

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）。
  /// [uploadDio] S3直接アップロード用のDioインスタンス（オプション、テスト用に注入可能）。
  AwsFileUploadService(this._client, {Dio? uploadDio})
      : _uploadDio = uploadDio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 30),
            ));

  /// ファイルをS3にアップロードする。
  ///
  /// 1. ファイルサイズとフォーマットのバリデーション
  /// 2. Pre-signed URL取得（POST /upload/presign）
  /// 3. S3に直接PUTアップロード（リトライ付き）
  /// 4. CloudFront URLを返却
  ///
  /// [fileBytes] アップロードするファイルのバイトデータ。
  /// [fileName] ファイル名（拡張子判定に使用）。
  /// [entityType] エンティティタイプ（S3パスのプレフィックスに使用）。
  ///
  /// Returns [FileUploadResult] アップロード成功時のURLとS3キー。
  /// Throws [FileValidationException] バリデーション失敗時。
  /// Throws [ApiException] ネットワークエラーやサーバーエラー時。
  Future<FileUploadResult> uploadFile({
    required Uint8List fileBytes,
    required String fileName,
    required String entityType,
  }) async {
    // Step 1: ファイルバリデーション（ネットワークリクエスト前）
    _validateFile(fileBytes, fileName);

    final extension = _getExtension(fileName);
    final contentType = allowedFormats[extension]!;

    // Step 2: Pre-signed URL取得
    final presignResponse = await _client.post<Map<String, dynamic>>(
      '/upload/presign',
      data: {
        'entity_type': entityType,
        'file_extension': extension,
        'content_type': contentType,
      },
      fromJson: (json) => json,
    );

    final presignedUrl = presignResponse['upload_url'] as String;
    final cloudFrontUrl = presignResponse['cdn_url'] as String;
    final s3Key = presignResponse['s3_key'] as String;

    // Step 3: S3にファイルをアップロード（リトライ付き）
    await _uploadToS3WithRetry(
      presignedUrl: presignedUrl,
      fileBytes: fileBytes,
      contentType: contentType,
    );

    // Step 4: 結果返却
    return FileUploadResult(
      url: cloudFrontUrl,
      s3Key: s3Key,
    );
  }

  /// File（dart:io）を直接アップロードする便利メソッド。
  ///
  /// [file] アップロードするファイル。
  /// [entityType] エンティティタイプ（events, posts, profiles等）。
  Future<FileUploadResult> uploadFileFromPath({
    required File file,
    required String entityType,
  }) async {
    final bytes = await file.readAsBytes();
    final fileName = file.path.split(Platform.pathSeparator).last;
    return uploadFile(
      fileBytes: bytes,
      fileName: fileName,
      entityType: entityType,
    );
  }

  /// ファイルのバリデーション（サイズとフォーマット）
  ///
  /// Requirements 12.2: ネットワークリクエスト前にバリデーションを実行する。
  /// 動画: 100MB上限、MP4/MOV
  /// 画像: 10MB上限、JPEG/PNG/GIF/WebP
  void _validateFile(Uint8List fileBytes, String fileName) {
    // ファイルフォーマットチェック
    final extension = _getExtension(fileName);
    if (!allowedFormats.containsKey(extension)) {
      throw FileValidationException(
        reason:
            'サポートされていないファイル形式です。JPEG, PNG, GIF, WebP, MP4, MOV形式のみアップロード可能です',
      );
    }

    // ファイルサイズチェック（動画は100MB、画像は10MB）
    final isVideo = _videoExtensions.contains(extension);
    final maxSize = isVideo ? maxVideoFileSizeBytes : maxFileSizeBytes;
    if (fileBytes.lengthInBytes > maxSize) {
      final sizeMB =
          (fileBytes.lengthInBytes / (1024 * 1024)).toStringAsFixed(1);
      final limitMB = isVideo ? '100' : '10';
      throw FileValidationException(
        reason:
            'ファイルサイズが上限を超えています。最大${limitMB}MBまでアップロード可能です（現在: ${sizeMB}MB）',
      );
    }
  }

  /// ファイル名から拡張子を小文字で取得する。
  String _getExtension(String fileName) {
    final parts = fileName.split('.');
    if (parts.length < 2) {
      return '';
    }
    return parts.last.toLowerCase();
  }

  /// S3にファイルをアップロードする（指数バックオフリトライ付き）。
  ///
  /// Requirements 12.4: 失敗時に最大3回リトライ（遅延: 1s, 2s, 4s）。
  /// Requirements 12.5: 全リトライ失敗時はエラーを伝搬する。
  Future<void> _uploadToS3WithRetry({
    required String presignedUrl,
    required Uint8List fileBytes,
    required String contentType,
  }) async {
    for (int attempt = 0; attempt < maxUploadRetries; attempt++) {
      try {
        await _uploadDio.put<void>(
          presignedUrl,
          data: Stream.fromIterable(fileBytes.map((e) => [e])),
          options: Options(
            headers: {
              'Content-Type': contentType,
              'Content-Length': fileBytes.lengthInBytes,
            },
            sendTimeout: const Duration(seconds: 30),
          ),
        );
        return; // アップロード成功
      } on DioException {
        // 最後のリトライでない場合は待機
        if (attempt < maxUploadRetries - 1) {
          final delay = retryBaseDelay * (1 << attempt); // 1s, 2s, 4s
          await Future.delayed(delay);
        }
      }
    }

    // 全リトライ失敗
    throw ApiException(
      message:
          'ファイルのアップロードに失敗しました。ネットワーク接続を確認して再度お試しください',
    );
  }

  /// S3パスパターンを生成する。
  ///
  /// Requirements 12.6: {entity_type}/{year}/{month}/{file_id}.{extension}
  ///
  /// [entityType] エンティティタイプ（events, posts, profiles等）。
  /// [fileId] ファイルの一意識別子（UUID）。
  /// [extension] ファイル拡張子（jpg, png, gif, webp）。
  /// [date] パス生成に使用する日時。省略時は現在時刻（UTC）。
  static String generateS3Key({
    required String entityType,
    required String fileId,
    required String extension,
    DateTime? date,
  }) {
    final now = date ?? DateTime.now().toUtc();
    final year = now.year.toString();
    final month = now.month.toString().padLeft(2, '0');
    return '$entityType/$year/$month/$fileId.$extension';
  }
}

import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api/api_error.dart';
import '../core/api/api_response.dart';
import '../models/event_submission.dart';

/// 掲載申請と画像アップロードAPI(api_contract 2.4 / 2.5)。
///
/// 画像添付の流れ: [presignUpload] → [uploadImage] → 得た `imageKey` を
/// `EventDraft.imageKey` に入れて [submit]。
class SubmissionRepository {
  /// [uploadDio] は `Authorization` を付けない別 Dio(S3 署名付きURLへのPUT用)。
  const SubmissionRepository(this._dio, this._uploadDio);

  final Dio _dio;
  final Dio _uploadDio;

  /// `POST /uploads/presign`。`contentType` 例 `image/jpeg`。
  Future<PresignedUpload> presignUpload({required String contentType}) =>
      guardApi(() async {
        final res = await _dio.post<dynamic>(
          '/uploads/presign',
          data: {'contentType': contentType},
        );
        return PresignedUpload.fromJson(res.dataMap);
      });

  /// 署名付きURLへ画像を `PUT`。`Content-Type` は presign 時と同じ値を渡す。
  Future<void> uploadImage({
    required String uploadUrl,
    required Uint8List bytes,
    required String contentType,
  }) => guardApi(() async {
    await _uploadDio.put<dynamic>(
      uploadUrl,
      data: Stream<List<int>>.value(bytes),
      options: Options(
        contentType: contentType,
        headers: {Headers.contentLengthHeader: bytes.length},
        responseType: ResponseType.plain,
      ),
    );
  });

  /// `POST /submissions`。必須欠落は `400 VALIDATION_ERROR`。
  Future<SubmissionReceipt> submit(EventSubmission submission) =>
      guardApi(() async {
        final res = await _dio.post<dynamic>(
          '/submissions',
          data: submission.toJson(),
        );
        return SubmissionReceipt.fromJson(res.dataMap);
      });
}

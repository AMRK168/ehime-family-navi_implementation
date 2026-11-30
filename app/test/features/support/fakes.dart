import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_submission.dart';
import 'package:ehime_navi_app/models/lister_code.dart';
import 'package:ehime_navi_app/models/user_attribute.dart';
import 'package:ehime_navi_app/repositories/attribute_repository.dart';
import 'package:ehime_navi_app/repositories/lister_repository.dart';
import 'package:ehime_navi_app/repositories/submission_repository.dart';

/// 申請 API の代役。呼ばれた順序と最後の申請内容を記録する。
class FakeSubmissionRepository extends SubmissionRepository {
  FakeSubmissionRepository() : super(Dio(), Dio());

  final List<String> calls = [];
  EventSubmission? submitted;

  /// 非 null の間、submit を完了させない(送信中の状態を作る)。
  Completer<void>? gate;
  ApiException? failure;

  @override
  Future<PresignedUpload> presignUpload({required String contentType}) async {
    calls.add('presign:$contentType');
    return const PresignedUpload(
      uploadUrl: 'https://s3.example/put',
      imageKey: 'uploads/abc.png',
    );
  }

  @override
  Future<void> uploadImage({
    required String uploadUrl,
    required Uint8List bytes,
    required String contentType,
  }) async {
    calls.add('upload:$contentType:${bytes.length}');
  }

  @override
  Future<SubmissionReceipt> submit(EventSubmission submission) async {
    calls.add('submit');
    await gate?.future;
    final failure = this.failure;
    if (failure != null) throw failure;
    submitted = submission;
    return const SubmissionReceipt(submissionId: 'sub_1', status: 'received');
  }
}

/// 掲載者コード API の代役。
class FakeListerRepository extends ListerRepository {
  FakeListerRepository() : super(Dio());

  final List<String> verified = [];
  final List<({String code, String eventId, ListingPatch patch})> updates = [];
  ApiException? verifyError;
  ApiException? listingsError;
  List<Event> listings = [];

  @override
  Future<ListerCode> verify(String code) async {
    verified.add(code);
    final error = verifyError;
    if (error != null) throw error;
    return ListerCode(code: code, valid: true);
  }

  @override
  Future<List<Event>> myListings(String code) async {
    final error = listingsError;
    if (error != null) throw error;
    return listings;
  }

  @override
  Future<Event> updateListing(
    String code,
    String eventId,
    ListingPatch patch,
  ) async {
    updates.add((code: code, eventId: eventId, patch: patch));
    return listings.firstWhere((e) => e.eventId == eventId);
  }
}

/// 属性 API の代役。
class FakeAttributeRepository extends AttributeRepository {
  FakeAttributeRepository() : super(Dio());

  final List<UserAttribute> saved = [];

  @override
  Future<void> save(UserAttribute attribute) async => saved.add(attribute);
}

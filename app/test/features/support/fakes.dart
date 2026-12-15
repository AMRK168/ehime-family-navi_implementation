import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_submission.dart';
import 'package:ehime_navi_app/models/listing_request.dart';
import 'package:ehime_navi_app/models/user_attribute.dart';
import 'package:ehime_navi_app/repositories/attribute_repository.dart';
import 'package:ehime_navi_app/repositories/business_repository.dart';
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

/// 事業者・掲載管理 API の代役。[isBusiness] は `GET /me/business` の答え(redeem 成功で true になる)。
class FakeBusinessRepository extends BusinessRepository {
  FakeBusinessRepository({this.isBusiness = false}) : super(Dio());

  bool isBusiness;
  int meCalls = 0;
  final List<String> redeemed = [];
  final List<({String eventId, SchedulePatch patch})> scheduleUpdates = [];
  final List<String> withdrawn = [];
  final List<({String eventId, ListingRequestDraft draft})> createdRequests =
      [];
  ApiException? meError;
  ApiException? redeemError;
  ApiException? listingsError;
  ApiException? scheduleError;
  List<Event> listings = [];
  List<ListingRequest> requests = [];

  @override
  Future<bool> me() async {
    meCalls++;
    final error = meError;
    if (error != null) throw error;
    return isBusiness;
  }

  @override
  Future<bool> redeem(String code) async {
    redeemed.add(code);
    final error = redeemError;
    if (error != null) throw error;
    isBusiness = true;
    return true;
  }

  @override
  Future<List<Event>> myListings() async {
    final error = listingsError;
    if (error != null) throw error;
    return listings;
  }

  @override
  Future<Event> updateSchedule(String eventId, SchedulePatch patch) async {
    scheduleUpdates.add((eventId: eventId, patch: patch));
    final error = scheduleError;
    if (error != null) throw error;
    return listings.firstWhere((e) => e.eventId == eventId);
  }

  @override
  Future<Event> withdraw(String eventId) async {
    withdrawn.add(eventId);
    return listings.firstWhere((e) => e.eventId == eventId);
  }

  @override
  Future<ListingRequest> createRequest(
    String eventId,
    ListingRequestDraft draft,
  ) async {
    createdRequests.add((eventId: eventId, draft: draft));
    return ListingRequest(
      requestId: 'req_${createdRequests.length}',
      eventId: eventId,
      type: draft.type,
      status: 'open',
    );
  }

  @override
  Future<List<ListingRequest>> listRequests({String? eventId}) async => [
    for (final r in requests)
      if (eventId == null || r.eventId == eventId) r,
  ];
}

/// 属性 API の代役。
class FakeAttributeRepository extends AttributeRepository {
  FakeAttributeRepository() : super(Dio());

  final List<UserAttribute> saved = [];

  @override
  Future<void> save(UserAttribute attribute) async => saved.add(attribute);
}

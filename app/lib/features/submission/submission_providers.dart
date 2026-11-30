import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/session/session_providers.dart';
import '../../core/storage/prefs_providers.dart';
import '../../models/event.dart';
import '../../models/event_submission.dart';
import '../../repositories/repository_providers.dart';
import 'picked_image.dart';

/// 申請フォームの進行状態。
enum SubmitPhase { editing, submitting, done }

/// 申請の状態。**電話番号・入力内容・画像は持たない**(画面のメモリ上のみ)。
class SubmitState {
  const SubmitState({this.phase = SubmitPhase.editing, this.error});

  final SubmitPhase phase;

  /// 直近の失敗メッセージ(`ApiException.message`)。
  final String? error;
}

/// S-09 の申請処理(画像アップロード → 申請送信)。
class SubmitController extends Notifier<SubmitState> {
  @override
  SubmitState build() {
    // データリセット等でゲストが変わったら初期状態に戻す。
    ref.watch(currentUserIdProvider);
    return const SubmitState();
  }

  /// 申請を送る。送信中の再呼び出しは無視する(二重送信防止)。成功したら true。
  Future<bool> submit({
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    required String locationName,
    required String description,
    required String phone,
    required bool phonePublishAllowed,
    PickedImage? image,
  }) async {
    if (state.phase == SubmitPhase.submitting) return false;
    state = const SubmitState(phase: SubmitPhase.submitting);
    try {
      final repository = ref.read(submissionRepositoryProvider);
      String? imageKey;
      if (image != null) {
        final presigned = await repository.presignUpload(
          contentType: image.contentType,
        );
        await repository.uploadImage(
          uploadUrl: presigned.uploadUrl,
          bytes: image.bytes,
          contentType: image.contentType,
        );
        imageKey = presigned.imageKey;
      }
      await repository.submit(
        EventSubmission(
          eventDraft: EventDraft(
            title: title,
            startDate: startDate,
            endDate: endDate,
            locationName: locationName,
            description: description,
            imageKey: imageKey,
          ),
          applicantContact: phone,
          phonePublishAllowed: phonePublishAllowed,
        ),
      );
      ref.read(analyticsProvider).log(AnalyticsEvents.submissionCompleted, {
        AnalyticsKeys.hasImage: image != null,
        AnalyticsKeys.phonePublishAllowed: phonePublishAllowed,
      });
      state = const SubmitState(phase: SubmitPhase.done);
      return true;
    } on Object catch (e) {
      // 想定外の例外でも「送信中」のまま固まらないようにする。
      state = SubmitState(error: ApiException.messageOf(e));
      return false;
    }
  }

  /// 完了画面からフォームを初期状態に戻す。
  void reset() => state = const SubmitState();
}

final submitControllerProvider = NotifierProvider<SubmitController, SubmitState>(
  SubmitController.new,
);

/// 自分の掲載イベント(S-11)。掲載者コードが変わると取り直す。
/// `FORBIDDEN`(コード失効)は画面側でコードを消して隠す。
final myListingsProvider = FutureProvider<List<Event>>((ref) async {
  final code = ref.watch(listerCodeProvider);
  if (code == null) return const [];
  return ref.watch(listerRepositoryProvider).myListings(code);
});

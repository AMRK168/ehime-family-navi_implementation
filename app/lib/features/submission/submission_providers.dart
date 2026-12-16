import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/session/session_providers.dart';
import '../../models/event.dart';
import '../../models/event_submission.dart';
import '../../repositories/repository_providers.dart';
import '../thread/thread_providers.dart';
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
  /// [draft] の imageKey は無視し、[image] があればアップロードして得たものを使う。
  /// [previousEventId] は再申請の元のイベント。成功したら再申請の状態を消す。
  Future<bool> submit({
    required EventDraft draft,
    required String phone,
    required bool phonePublishAllowed,
    PickedImage? image,
    String? previousEventId,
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
          eventDraft: draft.withImageKey(imageKey),
          applicantContact: phone,
          phonePublishAllowed: phonePublishAllowed,
          previousEventId: previousEventId,
        ),
      );
      ref.read(analyticsProvider).log(AnalyticsEvents.submissionCompleted, {
        AnalyticsKeys.hasImage: image != null,
        AnalyticsKeys.phonePublishAllowed: phonePublishAllowed,
      });
      ref.read(resubmitSourceProvider.notifier).clear();
      // 申請の履歴に新しいスレッドを出す(受付の知らせだけなら未読にはならない。isThreadUnread)。
      ref.invalidate(threadsProvider);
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

/// 再申請の元のイベント(掲載管理の「再申請」で入る)。null なら通常の申請。
/// 申請フォームはこれを見て、タイトル・場所・説明・ホームページ・料金・事前の予約・開催日の決め方・時間・時間の補足をコピーする
/// (日付・お休みの日・「日付を選ぶ」の日付はコピーしない)。
class ResubmitSourceNotifier extends Notifier<Event?> {
  @override
  Event? build() {
    ref.watch(currentUserIdProvider);
    return null;
  }

  void set(Event event) => state = event;

  void clear() => state = null;
}

final resubmitSourceProvider = NotifierProvider<ResubmitSourceNotifier, Event?>(
  ResubmitSourceNotifier.new,
);

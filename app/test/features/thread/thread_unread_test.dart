import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/core/session/session_providers.dart';
import 'package:ehime_navi_app/features/thread/thread_providers.dart';
import 'package:ehime_navi_app/models/thread.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

final _created = DateTime.utc(2026, 12, 1, 0, 0, 0);

ThreadSummary _thread(
  String id, {
  DateTime? lastOperator,
  String? eventId,
  bool noOperator = false,
}) => ThreadSummary(
  threadId: id,
  title: 'イベント $id',
  submissionStatus: ThreadSubmissionStatus.received,
  eventId: eventId,
  createdAt: _created,
  lastMessageAt: lastOperator ?? _created,
  lastOperatorMessageAt: noOperator ? null : (lastOperator ?? _created),
);

void main() {
  group('isThreadUnread', () {
    final later = DateTime.utc(2026, 12, 3);

    test('運営・システムのメッセージが無ければ未読でない', () {
      expect(isThreadUnread(_thread('a', noOperator: true), null), isFalse);
    });

    test('受付の知らせ(createdAt と同じ時刻)だけなら、開いていなくても未読でない', () {
      expect(isThreadUnread(_thread('a'), null), isFalse);
    });

    test('受付のあと運営から来ていて、まだ開いていなければ未読', () {
      expect(isThreadUnread(_thread('a', lastOperator: later), null), isTrue);
    });

    test('最後に見た日時より新しければ未読、同じか古ければ既読', () {
      final t = _thread('a', lastOperator: later);
      expect(isThreadUnread(t, DateTime.utc(2026, 12, 2)), isTrue);
      expect(isThreadUnread(t, later), isFalse);
      expect(isThreadUnread(t, DateTime.utc(2026, 12, 4)), isFalse);
    });
  });

  group('providers', () {
    Future<(TestHarness, FakeThreadRepository)> setup(
      List<ThreadSummary> threads, {
      Map<String, Object> prefs = const {},
    }) async {
      final repo = FakeThreadRepository(threads: threads);
      final h = await TestHarness.create(
        prefsValues: prefs,
        overrides: [
          threadRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue('u1'),
        ],
      );
      h.container.listen(unreadThreadIdsProvider, (_, _) {});
      await h.container.read(threadsProvider.future);
      return (h, repo);
    }

    test('未読のスレッドとタブの赤い点(掲載管理は eventId のあるものだけ)', () async {
      final (h, _) = await setup([
        _thread('t1', lastOperator: DateTime.utc(2026, 12, 2)),
        _thread('t2'),
      ]);
      expect(h.container.read(unreadThreadIdsProvider), {'t1'});
      expect(h.container.read(hasUnreadSubmitTabProvider), isTrue);
      expect(h.container.read(hasUnreadListingsTabProvider), isFalse);
    });

    test('掲載したイベントのスレッドが未読なら掲載管理にも赤い点', () async {
      final (h, _) = await setup([
        _thread('t1', lastOperator: DateTime.utc(2026, 12, 2), eventId: 'e1'),
      ]);
      expect(h.container.read(hasUnreadListingsTabProvider), isTrue);
      expect(h.container.read(threadForEventProvider('e1'))?.threadId, 't1');
      expect(h.container.read(threadForEventProvider('e9')), isNull);
    });

    test('既読にすると端末に保存し、印が消える。古い日時では戻さない', () async {
      final at = DateTime.utc(2026, 12, 2);
      final (h, _) = await setup([_thread('t1', lastOperator: at)]);
      final notifier = h.container.read(threadLastSeenProvider.notifier);
      await notifier.markSeen('t1', at);
      expect(h.container.read(unreadThreadIdsProvider), isEmpty);
      expect(h.prefs.getString('thread_last_seen'), contains('t1'));

      await notifier.markSeen('t1', DateTime.utc(2026, 11, 1));
      expect(h.container.read(threadLastSeenProvider)['t1'], at);
    });

    test('保存済みの「最後に見た日時」を読む', () async {
      final (h, _) = await setup(
        [_thread('t1', lastOperator: DateTime.utc(2026, 12, 2))],
        prefs: {'thread_last_seen': '{"t1":"2026-12-02T00:00:00.000Z"}'},
      );
      expect(h.container.read(unreadThreadIdsProvider), isEmpty);
    });

    test('一覧の取得に失敗したら空(印を出さない)', () async {
      final repo = FakeThreadRepository()
        ..listError = const ApiException(code: 'NETWORK', message: 'x');
      final h = await TestHarness.create(
        overrides: [
          threadRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue('u1'),
        ],
      );
      expect(await h.container.read(threadsProvider.future), isEmpty);
      expect(h.container.read(hasUnreadSubmitTabProvider), isFalse);
    });

    test('ゲストが無い間は問い合わせない', () async {
      final repo = FakeThreadRepository(threads: [_thread('t1')]);
      final h = await TestHarness.create(
        overrides: [threadRepositoryProvider.overrideWithValue(repo)],
      );
      expect(await h.container.read(threadsProvider.future), isEmpty);
      expect(repo.listCalls, 0);
    });
  });
}

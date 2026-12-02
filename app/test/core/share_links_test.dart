import 'package:ehime_navi_app/core/share/share_links.dart';
import 'package:ehime_navi_app/core/share/shared_link_providers.dart';
import 'package:ehime_navi_app/models/event.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('eventShareUri', () {
    test('公開環境では /e/{id}(サーバーがプレビュー付きページを返して詳細へ転送する)', () {
      final uri = eventShareUri(
        'evt_1',
        base: Uri.parse('https://d111.cloudfront.net/?a=1#/home'),
      );
      expect(uri.toString(), 'https://d111.cloudfront.net/e/evt_1');
    });

    test('ポート・パスは残し、クエリと既存のフラグメントは捨てる', () {
      final uri = eventShareUri(
        'evt_1',
        base: Uri.parse('http://localhost:8080/app/?a=1#/event/other'),
      );
      expect(uri.toString(), 'http://localhost:8080/app/#/event/evt_1');
    });

    test('作ったリンクから、同じIDを取り出せる(往復。開発中の #/event 形式)', () {
      final uri = eventShareUri(
        'evt_a-1_B',
        base: Uri.parse('http://localhost:8080/'),
      );
      expect(eventIdFromFragment(uri.fragment), 'evt_a-1_B');
    });
  });

  group('eventIdFromFragment', () {
    test('/event/{id} と #/event/{id} を受け付ける', () {
      expect(eventIdFromFragment('/event/evt_123'), 'evt_123');
      expect(eventIdFromFragment('#/event/evt_123'), 'evt_123');
    });

    test('形式が違う・空・想定外の文字は無視する(外部から来る値を遷移に使わない)', () {
      for (final f in [
        '',
        '/',
        '/home',
        '/event/',
        '/event/../x',
        '/event/a/b',
        '/event/%3Cscript%3E',
        '/event/a b',
        '/events/evt_1',
      ]) {
        expect(eventIdFromFragment(f), isNull, reason: f);
      }
      expect(
        eventIdFromFragment('/event/${'a' * 65}'),
        isNull,
        reason: '長すぎるID',
      );
    });
  });

  group('lineShareUri', () {
    test('LINE共有ボタンと同じ形式で、url と text をエンコードして渡す', () {
      final link = Uri.parse('https://example.com/#/event/evt_1');
      final uri = lineShareUri(url: link, text: 'えひめファミリーナビ: 秋まつり(11/21〜)');
      expect(uri.scheme, 'https');
      expect(uri.host, 'social-plugins.line.me');
      expect(uri.path, '/lineit/share');
      expect(uri.queryParameters['url'], 'https://example.com/#/event/evt_1');
      expect(uri.queryParameters['text'], 'えひめファミリーナビ: 秋まつり(11/21〜)');
      // フラグメントの # が生のまま残ると、LINE側でURLが途切れる。
      expect(
        uri.toString().contains(
          'url=https%3A%2F%2Fexample.com%2F%23%2Fevent%2Fevt_1',
        ),
        isTrue,
        reason: uri.toString(),
      );

      // スマホは LINE 公式の URL スキーム。本文とリンクを1通にまとめ、空白は %20(+ だと LINE でそのまま出る)。
      final mobile = lineShareUri(
        url: Uri.parse('https://example.com/e/evt_1'),
        text: 'えひめ 秋まつり',
        mobile: true,
      );
      expect(mobile.toString(), startsWith('https://line.me/R/share?text='));
      expect(mobile.toString(), isNot(contains('+')));
      expect(
        mobile.queryParameters['text'],
        'えひめ 秋まつり\nhttps://example.com/e/evt_1',
      );
    });
  });

  group('shareTextOf', () {
    test('イベント名と開始日を入れる。日付が無ければイベント名だけ', () {
      final withDate = Event(
        eventId: 'e',
        title: '秋まつり',
        source: EventSource.userSubmitted,
        startDate: DateTime.utc(2026, 11, 21, 3),
      );
      expect(shareTextOf(withDate), contains('秋まつり'));
      expect(shareTextOf(withDate), contains('11/21'));
      const noDate = Event(
        eventId: 'e',
        title: '秋まつり',
        source: EventSource.userSubmitted,
      );
      expect(shareTextOf(noDate), 'えひめファミリーナビ: 秋まつり');
    });
  });

  test('isLocalOnlyHost: 開発中のURLだけ true', () {
    expect(isLocalOnlyHost(Uri.parse('http://localhost:8080/')), isTrue);
    expect(isLocalOnlyHost(Uri.parse('http://127.0.0.1:3000/')), isTrue);
    expect(isLocalOnlyHost(Uri.parse('https://d111.cloudfront.net/')), isFalse);
  });

  group('PendingSharedEventNotifier', () {
    test('consume は値を1回だけ返す(同じリンクで二重に遷移しない)', () {
      final container = ProviderContainer(
        overrides: [pendingSharedEventProvider.overrideWith(_FixedPending.new)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(pendingSharedEventProvider.notifier);
      expect(container.read(pendingSharedEventProvider), 'evt_shared');
      expect(notifier.consume(), 'evt_shared');
      expect(notifier.consume(), isNull);
      expect(container.read(pendingSharedEventProvider), isNull);
    });

    test('テスト環境(URLにフラグメントが無い)では何も保留しない', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(pendingSharedEventProvider), isNull);
    });
  });
}

class _FixedPending extends PendingSharedEventNotifier {
  @override
  String? build() => 'evt_shared';
}

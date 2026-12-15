import 'package:flutter/material.dart';

import '../features/event_detail/event_detail_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/startup/startup_screen.dart';
import '../features/thread/thread_screen.dart';
import '../models/event.dart';
import 'main_navigation.dart';

/// 画面遷移ヘルパ。遷移は Navigator + MaterialPageRoute のみ(ルーターパッケージは使わない)。
/// 他の画面への遷移もここに関数を足して集約する。
abstract final class AppRouter {
  /// 任意の画面を push する。
  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.of(
      context,
    ).push<T>(MaterialPageRoute<T>(builder: (_) => page));
  }

  /// S-00 → タブシェルへ置換遷移(戻れない)。
  static Future<void> replaceWithMain(BuildContext context) {
    return Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const MainNavigation()),
    );
  }

  /// 全画面を破棄して S-00 からやり直す(データリセット後に使う)。
  static Future<void> restartApp(BuildContext context) {
    return Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const StartupScreen()),
      (_) => false,
    );
  }

  /// S-06 イベント詳細。`via` は `AnalyticsVia` の値。
  static Future<void> openEventDetail(
    BuildContext context, {
    required String eventId,
    required String via,
    Event? initialEvent,
  }) {
    return push<void>(
      context,
      EventDetailScreen(eventId: eventId, via: via, initialEvent: initialEvent),
    );
  }

  /// 運営とのやりとり(スレッド)。[title] は一覧にまだ無いときの見出し。
  static Future<void> openThread(
    BuildContext context, {
    required String threadId,
    required String title,
  }) {
    return push<void>(context, ThreadScreen(threadId: threadId, title: title));
  }

  /// S-14 設定。
  static Future<void> openSettings(BuildContext context) {
    return push<void>(context, const SettingsScreen());
  }
}

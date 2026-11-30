import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:ehime_navi_app/app/theme.dart';
import 'package:ehime_navi_app/core/analytics/analytics_service.dart';
import 'package:ehime_navi_app/core/storage/local_prefs.dart';
import 'package:ehime_navi_app/core/storage/prefs_providers.dart';
import 'package:ehime_navi_app/repositories/log_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 画面テスト用の共通準備。実ネットワークには出ない(repository は各テストで差し替える)。
class TestHarness {
  TestHarness._(this.container, this.prefs);

  final ProviderContainer container;
  final SharedPreferences prefs;

  static Future<TestHarness> create({
    Map<String, Object> prefsValues = const {},
    List<Override> overrides = const [],
  }) async {
    SharedPreferences.setMockInitialValues(prefsValues);
    final prefs = await SharedPreferences.getInstance();
    final local = LocalPrefs(prefs);
    final analytics = AnalyticsService(
      repository: LogRepository(Dio()),
      prefs: local,
      canSend: () => false,
    );
    final container = ProviderContainer(
      overrides: [
        localPrefsProvider.overrideWithValue(local),
        analyticsProvider.overrideWithValue(analytics),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    return TestHarness._(container, prefs);
  }

  /// 記録された行動ログ(eventType と payload)。
  List<Map<String, dynamic>> get logs => [
    for (final raw in prefs.getStringList('log_queue') ?? const <String>[])
      jsonDecode(raw) as Map<String, dynamic>,
  ];

  List<Map<String, dynamic>> logsOf(String eventType) => [
    for (final l in logs)
      if (l['eventType'] == eventType) l,
  ];

  Widget app(Widget home) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.build(brightness: Brightness.light),
      locale: const Locale('ja', 'JP'),
      supportedLocales: const [Locale('ja', 'JP')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  );
}

/// 縦長の画面サイズにして、スクロールなしでフォーム全体が見えるようにする。
void useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

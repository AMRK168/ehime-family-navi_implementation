import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/bootstrap.dart';
import 'app/theme.dart';
import 'app/web_frame.dart';
import 'core/analytics/analytics_service.dart';
import 'core/share/shared_link_providers.dart';
import 'core/storage/prefs_providers.dart';
import 'features/startup/startup_screen.dart';

Future<void> main() async {
  // 何よりも先にURLを読む(共有リンクの行き先。Flutter が起動後にURLを書き換えるため)。
  final launchFragment = Uri.base.fragment;
  final overrides = await bootstrap();
  runApp(
    ProviderScope(
      overrides: [initialFragmentProvider.overrideWithValue(launchFragment), ...overrides],
      child: const EhimeNaviApp(),
    ),
  );
}

class EhimeNaviApp extends ConsumerWidget {
  const EhimeNaviApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 行動ログサービスをアプリ全体の寿命で生成・開始する。
    ref.watch(analyticsProvider);
    return MaterialApp(
      title: 'えひめファミリーナビ',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(brightness: Brightness.light),
      darkTheme: AppTheme.build(brightness: Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      locale: const Locale('ja', 'JP'),
      supportedLocales: const [Locale('ja', 'JP')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => WebFrame(child: child ?? const SizedBox.shrink()),
      // URLが共有リンク(#/event/...)でも、必ず起動画面(home)から始める。URLの路線名を初期ルートにすると、
      // 未定義の路線として扱われ画面が出ない。リンクの行き先は pendingSharedEventProvider が持ち、
      // MainNavigation が表示されたときに開く。
      initialRoute: '/',
      home: const StartupScreen(),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_prefs.dart';

/// `bootstrap()` が SharedPreferences を読み込んで override する。
final localPrefsProvider = Provider<LocalPrefs>(
  (ref) => throw UnimplementedError('bootstrap() で override すること'),
);

/// テーマ(ライト/ダーク)。既定はライト。
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.read(localPrefsProvider).themeMode == 'dark'
      ? ThemeMode.dark
      : ThemeMode.light;

  Future<void> set(ThemeMode mode) async {
    final value = mode == ThemeMode.dark ? 'dark' : 'light';
    await ref.read(localPrefsProvider).setThemeMode(value);
    state = value == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// ニックネーム(端末内のみ・アプリ内表示用)。空文字=未設定。
class NicknameNotifier extends Notifier<String> {
  @override
  String build() => ref.read(localPrefsProvider).nickname;

  Future<void> set(String nickname) async {
    final trimmed = nickname.trim();
    await ref.read(localPrefsProvider).setNickname(trimmed);
    state = trimmed;
  }
}

final nicknameProvider = NotifierProvider<NicknameNotifier, String>(
  NicknameNotifier.new,
);

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_prefs.dart';

/// `bootstrap()` が SharedPreferences を読み込んで override する。
final localPrefsProvider = Provider<LocalPrefs>(
  (ref) => throw UnimplementedError('bootstrap() で override すること'),
);

/// 掲載者コード。null=未登録。登録済みなら MainNavigation に「掲載管理」タブが出る。
class ListerCodeNotifier extends Notifier<String?> {
  @override
  String? build() => ref.read(localPrefsProvider).listerCode;

  Future<void> set(String code) async {
    await ref.read(localPrefsProvider).setListerCode(code);
    state = code;
  }

  Future<void> clear() async {
    await ref.read(localPrefsProvider).removeListerCode();
    state = null;
  }
}

final listerCodeProvider = NotifierProvider<ListerCodeNotifier, String?>(
  ListerCodeNotifier.new,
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

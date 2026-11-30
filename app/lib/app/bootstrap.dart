import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/diagnostics/crash_log.dart';
import '../core/storage/local_prefs.dart';
import '../core/storage/prefs_providers.dart';

/// 起動初期化。ProviderScope に渡す override を返す。
/// - Flutter バインディング初期化
/// - `intl` を日本語(ja_JP)で初期化
/// - SharedPreferences を読み込み、`localPrefsProvider` に注入
Future<List<Override>> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'ja_JP';
  await initializeDateFormatting('ja_JP');
  final prefs = await SharedPreferences.getInstance();
  final localPrefs = LocalPrefs(prefs);
  installCrashLogHooks(CrashLog(localPrefs));
  return [localPrefsProvider.overrideWithValue(localPrefs)];
}

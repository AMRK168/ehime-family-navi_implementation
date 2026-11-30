import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 外部アプリ(ブラウザ・電話)を開く。失敗は false で返し、呼び出し側が SnackBar を出す。
abstract final class ExternalLauncher {
  /// http/https で、ホストを持つ URL だけ受け付ける。それ以外は null。
  static Uri? parseHttpUrl(String? raw) {
    final uri = Uri.tryParse(raw?.trim() ?? '');
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  /// 出典 URL の表示用ホスト名。不正なら null。
  static String? hostOf(String? raw) => parseHttpUrl(raw)?.host;

  /// 外部ブラウザで開く。URL が不正、または開けなければ false。
  static Future<bool> openUrl(String? raw) async {
    final uri = parseHttpUrl(raw);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  }

  /// 電話アプリで発信画面を開く(`tel:`)。数字と `+` 以外は取り除く。
  static Future<bool> dial(String phone) async {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (number.isEmpty) return false;
    try {
      return await launchUrl(Uri(scheme: 'tel', path: number));
    } on PlatformException {
      return false;
    }
  }
}

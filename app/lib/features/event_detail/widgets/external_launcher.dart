import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 外部アプリ(ブラウザ・電話)を開く。失敗は false で返し、呼び出し側が SnackBar を出す。
abstract final class ExternalLauncher {
  /// スマホ(iPhone / Android)か。Flutter Web では defaultTargetPlatform がブラウザの OS を表す。
  static bool get isMobileDevice =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  /// 表示用に短くした URL(ホスト名 + パス。`www.`・末尾の `/`・クエリは省く)。不正なら null。
  static String? shortLabelOf(String? raw, {int maxLength = 40}) {
    final uri = parseHttpUrl(raw);
    if (uri == null) return null;
    final host = uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    final label = '$host$path';
    return label.length <= maxLength
        ? label
        : '${label.substring(0, maxLength - 1)}…';
  }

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

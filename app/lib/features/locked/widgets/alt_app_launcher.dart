import 'package:url_launcher/url_launcher.dart';

/// 代替サービス(LINE / Instagram)のWebページを新しいタブで開く。
/// スマホのブラウザでは、各サービスがアプリへ引き継ぐ。
/// 開けなければ false。例外は呼び出し側へ出さない。
Future<bool> launchAltApp({required Uri webUri}) async {
  try {
    return await launchUrl(webUri, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Instagram の新規投稿(カメラ)画面。公式に文書化された機能ではないため、将来使えなくなる可能性がある。
final Uri kInstagramComposeUri = Uri.parse('instagram://camera');

/// Instagram の Web 版(アプリが無い・PC のとき)。
final Uri kInstagramWebUri = Uri.parse('https://www.instagram.com/');

/// Flutter Web では defaultTargetPlatform がブラウザの OS(iPhone / Android)を表す。
bool get isMobileBrowser =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

/// 投稿画面を開く。スマホは Instagram アプリの新規投稿画面、PC は Web 版。
///
/// アプリの URL スキームは同じタブで開く(`_self`)。新しいタブで開くと、iPhone では空のタブが残るため。
/// アプリが入っていない場合はブラウザが開けないと表示するだけなので、呼び出し側で Web 版への案内を出す。
Future<bool> openInstagramComposer() async {
  try {
    if (isMobileBrowser) {
      return await launchUrl(kInstagramComposeUri, webOnlyWindowName: '_self');
    }
    return await launchUrl(
      kInstagramWebUri,
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    return false;
  }
}

/// Instagram の Web 版を開く(アプリが開かなかったときの予備)。
Future<bool> openInstagramWeb() async {
  try {
    return await launchUrl(
      kInstagramWebUri,
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    return false;
  }
}

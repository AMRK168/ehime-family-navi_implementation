import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// url_launcher の呼び出しを `メソッド名:URL` で記録する。[opens] が false なら「開けなかった」を返す。
List<String> mockUrlLauncher({bool opens = true}) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final launched = <String>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    launched.add('${call.method}:${(call.arguments as Map)['url']}');
    return opens;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return launched;
}

/// クリップボードに入れた文字列を記録する。
List<String> mockClipboard() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final copied = <String>[];
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      copied.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

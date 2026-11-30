import '../../models/event.dart';

// イベントの共有リンクと、LINE共有用のURL。画面にもプラグインにも依存しない純粋な関数。
//
// 共有リンクは「今開いているこのアプリのURL」に `#/event/{eventId}` を付けたもの。
// 公開先(CloudFront のURLや独自ドメイン)が決まっていなくても、開いている場所のURLで正しく作れる。
// Flutter Web は既定でハッシュ形式のURLなので、サーバー側のルーティング設定は要らない。

/// 共有リンクのうち、イベントを指すフラグメントの形式。
const String _eventFragmentPrefix = '/event/';

/// 共有するイベントの絶対URL。[base] は現在のURL(既定は [Uri.base])。クエリとフラグメントは捨てる。
Uri eventShareUri(String eventId, {Uri? base}) {
  final b = base ?? Uri.base;
  return Uri(
    scheme: b.scheme,
    host: b.host,
    port: b.hasPort ? b.port : null,
    path: b.path.isEmpty ? '/' : b.path,
    fragment: '$_eventFragmentPrefix${Uri.encodeComponent(eventId)}',
  );
}

/// URLのフラグメント(`#` の後ろ)から、共有されたイベントIDを取り出す。形式が違えば null。
///
/// 受け取るのは `/event/{eventId}` だけ。IDは英数字・`_`・`-` に限り、それ以外は無視する
/// (リンクは外部から来るため、想定外の文字列を画面遷移に使わない)。
String? eventIdFromFragment(String fragment) {
  final f = fragment.startsWith('#') ? fragment.substring(1) : fragment;
  if (!f.startsWith(_eventFragmentPrefix)) return null;
  final id = Uri.decodeComponent(f.substring(_eventFragmentPrefix.length));
  return RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id) ? id : null;
}

/// LINEの共有画面を開くURL(LINE Social Plugins の共有ボタンと同じ形式)。
/// スマホではLINEアプリが開き、PCではLINEのWeb共有ページが開く。
Uri lineShareUri({required Uri url, required String text}) {
  return Uri.https('social-plugins.line.me', '/lineit/share', {
    'url': url.toString(),
    'text': text,
  });
}

/// 共有メッセージ。リンク先のプレビューは固定の文言なので、イベント名はここに入れる。
String shareTextOf(Event event) {
  final start = event.startDate?.toLocal();
  final when = start == null ? '' : '(${start.month}/${start.day}〜)';
  return 'えひめファミリーナビ: ${event.title}$when';
}

/// 開発中のURL(同じPCでしか開けない)か。
bool isLocalOnlyHost(Uri uri) {
  final h = uri.host;
  return h == 'localhost' || h == '127.0.0.1' || h == '::1' || h == '' || h.endsWith('.local');
}

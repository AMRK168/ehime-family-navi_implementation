import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// `window.google.maps` があれば Maps JavaScript API は読み込み済み。
bool get isMapsApiLoaded {
  if (!globalContext.has('google')) return false;
  final google = globalContext['google'];
  return google.isA<JSObject>() && (google as JSObject).has('maps');
}

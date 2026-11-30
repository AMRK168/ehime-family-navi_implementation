// Google Maps JavaScript API が読み込まれているか(`isMapsApiLoaded`)。
//
// `web/config.js` に `mapsApiKey` があるときだけ `web/index.html` が API を読み込む。
// ブラウザ以外(`flutter test` など)では常に false。
export 'maps_availability_stub.dart'
    if (dart.library.js_interop) 'maps_availability_web.dart';

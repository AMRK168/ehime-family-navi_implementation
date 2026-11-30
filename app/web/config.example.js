// 実行時設定の雛形。これを同じフォルダに config.js としてコピーして使う(config.js は git に載せない)。
//   Copy-Item web\config.example.js web\config.js
// mapsApiKey: Google Maps JavaScript API のキー(ブラウザ用)。空なら地図検索は案内文を表示し、他の機能は通常どおり動く。
//   ブラウザで使うキーは、ページを開いた人には必ず見える。Google Cloud 側で
//   「ウェブサイトの制限(公開するURL)」と「API の制限(Maps JavaScript API のみ)」を必ず掛けること。
//   サーバー用の Geocoding キー(backend の GOOGLE_GEOCODING_API_KEY)とは別のキーにする。
// AWS へのデプロイ時は、この内容ではなく infra が環境変数 MAPS_API_KEY から config.js を作って配信する。
window.EHIME_CONFIG = {
  mapsApiKey: '',
};

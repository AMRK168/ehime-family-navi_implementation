# ローカル起動スクリプト(AWS不要)。PowerShell でリポジトリのルートに移動して実行する:
#   .\start-local.ps1
# 1. 初回だけ backend の依存関係を入れ、サンプルデータを投入する
# 2. ローカルAPI(http://localhost:3000)を別ウィンドウで起動する
# 3. このウィンドウで Chrome 向けにアプリを起動する(終了は q)
# 実行ポリシーで止まる場合: powershell -ExecutionPolicy Bypass -File .\start-local.ps1

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$backend = Join-Path $root 'backend'
$app = Join-Path $root 'app'

foreach ($cmd in 'node', 'npm', 'flutter') {
  if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
    throw "$cmd が見つかりません。インストールしてからやり直してください。"
  }
}

if (-not (Test-Path (Join-Path $backend 'node_modules'))) {
  Write-Host '[1/3] backend の依存関係をインストールします...'
  npm --prefix $backend install
}
$env:ADMIN_API_KEY = 'dev-admin-key'   # ローカル専用の運営用キー
$env:GEOCODE_DISABLED = '1'            # ローカルでは外部の住所検索を呼ばない
if (-not (Test-Path (Join-Path $backend '.local-data'))) {
  Write-Host '[1/3] サンプルデータを投入します...'
  npm --prefix $backend run seed
}

Write-Host '[2/3] ローカルAPIを別ウィンドウで起動します (http://localhost:3000)'
$apiCommand = "`$env:ADMIN_API_KEY='dev-admin-key'; `$env:GEOCODE_DISABLED='1'; Set-Location '$backend'; npm run dev"
Start-Process powershell -ArgumentList '-NoExit', '-Command', $apiCommand

Write-Host '[3/3] アプリを Chrome で起動します (初回は数分かかります)'
Set-Location $app
# 地図のキーは git に載せない web/config.js に書く。無ければ雛形(キー空 = 地図は案内文)から作る。
if (-not (Test-Path 'web\config.js')) {
  Copy-Item 'web\config.example.js' 'web\config.js'
}
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000

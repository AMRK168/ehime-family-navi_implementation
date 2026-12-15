# 運営の管理画面を起動し、ブラウザで開く(このPCの中だけで動く)。
#   powershell -ExecutionPolicy Bypass -File .\admin\start-admin.ps1
# 終了はこのウィンドウで Ctrl+C。
# 運営用キーは環境変数 ADMIN_API_KEY、無ければ backend/.env.deploy から読む(画面には出さない)。
# ポートは ADMIN_CONSOLE_PORT(既定 4100)。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  throw 'node が見つかりません。Node.js 22.6 以上をインストールしてからやり直してください。'
}

# Node 23.6 より前は、型の除去にフラグが要る。
$nodeArgs = @()
$version = [version](node -p "process.versions.node")
if ($version -lt [version]'22.6.0') { throw "Node.js 22.6 以上が必要です(今は $version)。" }
if ($version -lt [version]'23.6.0') { $nodeArgs += '--experimental-strip-types' }
$nodeArgs += 'admin/server.ts'

$port = if ($env:ADMIN_CONSOLE_PORT) { [int]$env:ADMIN_CONSOLE_PORT } else { 4100 }
$url = "http://127.0.0.1:$port/"

Push-Location $root
$proc = $null
try {
  $proc = Start-Process -FilePath 'node' -ArgumentList $nodeArgs -NoNewWindow -PassThru
  # 待ち受けを始めるまで待つ(最大10秒)。
  $ready = $false
  for ($i = 0; $i -lt 50 -and -not $ready; $i++) {
    if ($proc.HasExited) { throw '管理画面のサーバーが起動できませんでした。上のメッセージを確認してください。' }
    $client = New-Object System.Net.Sockets.TcpClient
    try {
      $client.Connect('127.0.0.1', $port)
      $ready = $true
    } catch {
      Start-Sleep -Milliseconds 200
    } finally {
      $client.Close()
    }
  }
  if (-not $ready) { throw "ポート $port で待ち受けを確認できませんでした。" }
  Start-Process $url
  Wait-Process -Id $proc.Id
} finally {
  if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue }
  Pop-Location
}

# ローカルPCで、収集(npm run collect-local)を毎日自動実行する Windows タスクを登録/解除する。
#
#   登録: powershell -ExecutionPolicy Bypass -File .\scripts\schedule-local-collection.ps1
#         (時刻を変える: -Time 05:30)
#   解除: powershell -ExecutionPolicy Bypass -File .\scripts\schedule-local-collection.ps1 -Unregister
#   確認: Get-ScheduledTask -TaskName EhimeNavi-Collect | Get-ScheduledTaskInfo
#
# - ログインしている間だけ動く(パスワードは保存しない)。PCが寝ていて実行時刻を過ぎた場合は、起動後に実行する。
# - Gemini の1日の上限・優先度・延期は collect-local 側で制御されるので、毎日実行して構わない。
# - ログ: backend\.local-data\collect.log(追記)。
# - これはローカル確認用。本番は AWS の EventBridge(infra)が毎日 04:00 JST に実行する。両方を動かすと
#   ローカルとAWSで別々にGeminiを使うので、AWSへ切り替えたらこのタスクは解除すること。
param(
  [string]$Time = '04:00',
  [switch]$Unregister
)

$ErrorActionPreference = 'Stop'
$taskName = 'EhimeNavi-Collect'

if ($Unregister) {
  if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    Write-Host "タスク $taskName を解除しました。"
  } else {
    Write-Host "タスク $taskName は登録されていません。"
  }
  return
}

$backend = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $backend '.env'))) { throw "$backend\.env がありません(GEMINI_API_KEY が必要です)。" }
if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { throw 'npm が見つかりません。Node.js をインストールしてください。' }

$log = Join-Path $backend '.local-data\collect.log'
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null

# cmd 経由にして、標準出力・標準エラーをそのままUTF-8のログへ追記する。
$command = "cd /d `"$backend`" && echo ==== %DATE% %TIME% ==== >> `"$log`" && npm run collect-local >> `"$log`" 2>&1"
$action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c $command"
$trigger = New-ScheduledTaskTrigger -Daily -At $Time
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings `
  -Description 'えひめファミリーナビ: イベント収集(ローカル確認用)' -Force | Out-Null
Write-Host "タスク $taskName を登録しました(毎日 $Time)。ログ: $log"

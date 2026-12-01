# backend/.env.deploy(git の対象外)の値を環境変数にして、CDK を実行する。
#   .\cdk-with-env.ps1 deploy        # デプロイ
#   .\cdk-with-env.ps1 diff          # 変更点の確認
#   .\cdk-with-env.ps1 bootstrap     # 初回の準備
# プロファイルは ehime-navi(aws login --profile ehime-navi でログインしておく)。
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$CdkArgs)
$ErrorActionPreference = 'Stop'
$envFile = Join-Path $PSScriptRoot '..\backend\.env.deploy'
if (-not (Test-Path $envFile)) { throw "$envFile がありません。" }
foreach ($line in Get-Content $envFile) {
  if ($line -match '^\s*([A-Z0-9_]+)=(.*)$' -and $Matches[2] -ne '') {
    Set-Item -Path "env:$($Matches[1])" -Value $Matches[2]
  }
}
Set-Location $PSScriptRoot
npx cdk @CdkArgs --profile ehime-navi
exit $LASTEXITCODE

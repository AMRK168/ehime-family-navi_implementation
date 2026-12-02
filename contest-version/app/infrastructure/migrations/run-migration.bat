@echo off
REM ============================================
REM Migration 002 Runner
REM ============================================
REM 1. pgモジュール含むZIPを作成
REM 2. events-dev Lambdaに一時デプロイ
REM 3. テスト実行（マイグレーションSQL実行）
REM 4. 完了後にdeploy.batで元に戻す
REM ============================================

setlocal
set REGION=ap-northeast-1
set FUNCTION_NAME=ehime-navi-events-dev
set SCRIPT_DIR=%~dp0
set TEMP_DIR=%SCRIPT_DIR%migration-temp

echo ============================================
echo Migration Runner
echo ============================================

REM Step 1: 一時ディレクトリ作成
echo.
echo [1/4] Preparing migration package...
if exist "%TEMP_DIR%" rmdir /s /q "%TEMP_DIR%"
mkdir "%TEMP_DIR%"

REM migration runner を index.js としてコピー
copy "%SCRIPT_DIR%004_experiment_runner.js" "%TEMP_DIR%\index.js" >nul

REM pgモジュールをlambda-prodからコピー
echo   Copying node_modules (pg)...
mkdir "%TEMP_DIR%\node_modules"
xcopy "%SCRIPT_DIR%..\lambda-prod\node_modules" "%TEMP_DIR%\node_modules\" /E /Q /Y >nul

REM Step 2: ZIP作成
echo.
echo [2/4] Creating ZIP...
cd /d "%TEMP_DIR%"
powershell -Command "Compress-Archive -Path '.\*' -DestinationPath '%SCRIPT_DIR%migration-002.zip' -Force"
cd /d "%SCRIPT_DIR%"

REM Step 3: Lambda にデプロイ
echo.
echo [3/4] Deploying migration to %FUNCTION_NAME%...
aws lambda update-function-code --function-name %FUNCTION_NAME% --zip-file fileb://%SCRIPT_DIR%migration-002.zip --region %REGION%

if %ERRORLEVEL% neq 0 (
    echo ERROR: Lambda deploy failed
    goto cleanup
)

REM 少し待つ（デプロイ反映）
echo   Waiting for deployment...
timeout /t 5 /nobreak >nul

REM Step 4: テスト実行
echo.
echo [4/4] Running migration...
aws lambda invoke --function-name %FUNCTION_NAME% --payload "{}" --region %REGION% "%SCRIPT_DIR%migration-result.json"

if %ERRORLEVEL% neq 0 (
    echo ERROR: Lambda invoke failed
    goto cleanup
)

echo.
echo ============================================
echo Migration result:
echo ============================================
type "%SCRIPT_DIR%migration-result.json"
echo.
echo.
echo ============================================
echo DONE! Now run deploy.bat to restore events-dev
echo ============================================

:cleanup
REM 一時ファイル削除
rmdir /s /q "%TEMP_DIR%" 2>nul
del "%SCRIPT_DIR%migration-002.zip" 2>nul

endlocal

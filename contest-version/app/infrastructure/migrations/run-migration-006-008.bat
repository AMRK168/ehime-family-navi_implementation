@echo off
chcp 65001 >nul
REM ============================================
REM Migration Runner: 006, 007, 008
REM ============================================
REM 手順:
REM   1. migration-runner.jsとSQLファイルをZIPに固める
REM   2. events-dev Lambdaに一時デプロイ
REM   3. 実行（マイグレーションSQL実行）
REM   4. 結果確認
REM   5. deploy.batで元に戻す
REM ============================================

setlocal
set REGION=ap-northeast-1
set FUNCTION_NAME=ehime-navi-events-dev
set SCRIPT_DIR=%~dp0
set TEMP_DIR=%SCRIPT_DIR%migration-temp

echo ============================================
echo Migration Runner: 006 + 007 + 008
echo ============================================

REM Step 1: 一時ディレクトリ作成
echo.
echo [1/4] Preparing migration package...
if exist "%TEMP_DIR%" rmdir /s /q "%TEMP_DIR%"
mkdir "%TEMP_DIR%"

REM migration runnerをindex.jsとしてコピー
copy "%SCRIPT_DIR%migration_006_008_runner.js" "%TEMP_DIR%\index.js" >nul

REM SQLファイルをコピー
copy "%SCRIPT_DIR%006_event_time_window.sql" "%TEMP_DIR%\006.sql" >nul
copy "%SCRIPT_DIR%007_event_sources_admin_columns.sql" "%TEMP_DIR%\007.sql" >nul
copy "%SCRIPT_DIR%008_event_sources_platform_columns.sql" "%TEMP_DIR%\008.sql" >nul
copy "%SCRIPT_DIR%009_reviewer_user.sql" "%TEMP_DIR%\009_reviewer_user.sql" >nul

REM pgモジュールをlambda-prodからコピー
echo   Copying node_modules (pg)...
mkdir "%TEMP_DIR%\node_modules"
xcopy "%SCRIPT_DIR%..\lambda-prod\node_modules" "%TEMP_DIR%\node_modules\" /E /Q /Y >nul

REM Step 2: ZIP作成
echo.
echo [2/4] Creating ZIP...
cd /d "%TEMP_DIR%"
powershell -Command "Compress-Archive -Path '.\*' -DestinationPath '%SCRIPT_DIR%migration-006-008.zip' -Force"
cd /d "%SCRIPT_DIR%"

REM Step 3: Lambda にデプロイ
echo.
echo [3/4] Deploying migration to %FUNCTION_NAME%...
aws lambda update-function-code --function-name %FUNCTION_NAME% --zip-file fileb://%SCRIPT_DIR%migration-006-008.zip --region %REGION%

if %ERRORLEVEL% neq 0 (
    echo ERROR: Lambda deploy failed
    goto cleanup
)

REM 待機（デプロイ反映）
echo   Waiting for deployment...
timeout /t 5 /nobreak >nul

REM Step 4: 実行
echo.
echo [4/4] Running migrations 006, 007, 008...
aws lambda invoke --function-name %FUNCTION_NAME% --payload "{}" --cli-binary-format raw-in-base64-out --region %REGION% "%SCRIPT_DIR%migration-result.json"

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
echo DONE!
echo ============================================
echo.
echo 次のステップ:
echo   1. 結果を確認してエラーがないことを確認
echo   2. cd ..\lambda-prod
echo   3. deploy.bat を実行して events-dev を正規コードに復旧
echo.

:cleanup
rmdir /s /q "%TEMP_DIR%" 2>nul
del "%SCRIPT_DIR%migration-006-008.zip" 2>nul

endlocal

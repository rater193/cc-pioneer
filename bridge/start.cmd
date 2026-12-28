@echo off
cd /d "%~dp0"
if exist "%APPDATA%\npm\node_modules\n8n\node_modules\ws\package.json" set "NODE_PATH=%APPDATA%\npm\node_modules\n8n\node_modules"
node server.cjs serve
if errorlevel 1 pause

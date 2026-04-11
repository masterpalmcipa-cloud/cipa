@echo off
REM Atalho para rodar verificar-projeto.ps1 (mesma pasta do .cmd).
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0verificar-projeto.ps1"
exit /b %ERRORLEVEL%

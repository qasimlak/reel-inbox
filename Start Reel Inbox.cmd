@echo off
title Reel Inbox
cd /d "%~dp0pc-app"
where uv >nul 2>nul
if errorlevel 1 (
  echo   One helper program is missing. Run this once, then try again:
  echo   winget install astral-sh.uv
  pause
  exit /b 1
)
rem A short folder, because some Windows libraries fail on long paths.
set "UV_PROJECT_ENVIRONMENT=%USERPROFILE%\.reel-inbox\app"
uv run --no-dev --python 3.13 python -m reel_inbox %*
if errorlevel 1 pause

@echo off
title Connect Claude to Reel Inbox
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
where claude >nul 2>nul
if errorlevel 1 (
  echo   Claude Code is not installed on this PC.
  pause
  exit /b 1
)
uv sync --no-dev --python 3.13
if errorlevel 1 pause & exit /b 1
call claude mcp remove --scope user reels >nul 2>nul
call claude mcp add --scope user reels -- "%UV_PROJECT_ENVIRONMENT%\Scripts\python.exe" "%~dp0pc-app\claude_connector.py"
echo.
echo   Done. Start a new Claude session and ask: what is in my reel inbox?
pause

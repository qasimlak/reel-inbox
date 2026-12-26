@echo off
title Build the Reel Inbox phone app
cd /d "%~dp0"
rem Only for 64-bit phones, which is nearly all of them. That makes the app a third of the size.
call flutter build apk --release --target-platform android-arm64
if errorlevel 1 pause & exit /b 1
copy /y "build\app\outputs\flutter-apk\app-release.apk" "ReelInbox.apk" >nul
echo   Done. Phones can now install it from the page behind the code in Settings.
pause

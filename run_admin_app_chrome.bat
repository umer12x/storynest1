@echo off
title StoryNest Admin App (Chrome Desktop)
echo =========================================================
echo   Starting StoryNest Admin Application in Chrome...
echo =========================================================
cd /d "%~dp0storynest_admin"
flutter run -d chrome
pause

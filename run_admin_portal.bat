@echo off
title StoryNest Admin Web Portal
echo =========================================================
echo   Starting StoryNest Standalone Admin Web Portal...
echo =========================================================
cd /d "%~dp0"
python run_admin_portal.py
pause

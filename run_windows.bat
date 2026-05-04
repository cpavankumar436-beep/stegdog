@echo off
echo ============================================
echo   The Steg Dog - Startup Script (Windows)
echo ============================================

echo.
echo [1/2] Starting Python server...
cd server
pip install -r requirements.txt --quiet
start "StegDog Server" python Server.py
cd ..

echo [2/2] Waiting 2 seconds then launching Flutter app...
timeout /t 2 /nobreak >nul

echo Running Flutter app in Chrome...
flutter run -d chrome

pause

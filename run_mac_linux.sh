#!/bin/bash
echo "============================================"
echo "  The Steg Dog - Startup Script (Mac/Linux)"
echo "============================================"

echo ""
echo "[1/2] Starting Python server..."
cd server
pip install -r requirements.txt --quiet
python3 Server.py &
SERVER_PID=$!
cd ..

echo "[2/2] Waiting 2 seconds then launching Flutter app..."
sleep 2

echo "Running Flutter app in Chrome..."
flutter run -d chrome

# When Flutter exits, kill the server
kill $SERVER_PID

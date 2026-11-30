#!/bin/zsh
# Local Media Viewer - Drive Launcher
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

echo "=========================================================="
echo "  LOCAL MEDIA VIEWER"
echo "=========================================================="
echo "Running from: $DIR"
echo ""

# Start Vite local server
npm run dev -- --host &
DEV_PID=$!

# Wait for Vite server to initialize
sleep 2

# Open in default browser
open "http://localhost:5173"

echo ""
echo "Media Viewer is running on http://localhost:5173"
echo "Press Ctrl+C to stop the media server."
wait $DEV_PID

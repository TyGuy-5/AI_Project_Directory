#!/bin/zsh
# Vesper Media System - Sovereign LaCie Drive Launcher
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

echo "=========================================================="
echo "  VESPER MEDIA SYSTEM (SOVEREIGN LACIE VAULT)"
echo "=========================================================="
echo "Running directly from: $DIR"
echo ""

# Start Vite local server
npm run dev -- --host &
DEV_PID=$!

# Wait for Vite server to initialize
sleep 2

# Open in default browser
open "http://localhost:5173"

echo ""
echo "Vesper is running on http://localhost:5173"
echo "Press Ctrl+C to stop the media server."
wait $DEV_PID

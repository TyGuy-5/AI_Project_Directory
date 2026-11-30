#!/bin/bash
# OmniSuite Lite Launcher
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=================================================="
echo "⚡ Starting OmniSuite Lite..."
echo "Lightweight Microsoft Office & Adobe Suite Studio"
echo "=================================================="
npm run dev -- --host

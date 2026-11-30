#!/bin/bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=================================================="
echo "⚡ Starting OmniSuite Lite..."
echo "=================================================="
open "http://localhost:3000"
npm run dev -- --port 3000

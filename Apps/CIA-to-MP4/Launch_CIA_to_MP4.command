#!/bin/bash
set -e
cd "$(dirname "$0")"

PORT="${PORT:-5080}"
URL="http://127.0.0.1:${PORT}"

# Open browser shortly after server starts
(
  sleep 1.2
  open "$URL"
) &

echo "Starting CIA to MP4 Converter at $URL"
echo "Press Ctrl+C to stop."
exec python3 app.py

#!/bin/zsh
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"
node scripts/verify_library.cjs
echo ""
read -p "Press [Enter] to exit..."

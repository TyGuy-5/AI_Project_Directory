#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/.."

echo "Building C++ Textbook PDF..."
python3 scripts/build_pdf.py
echo "Done! PDF is at compiled_pdfs/Cpp_Textbook_Final.pdf"

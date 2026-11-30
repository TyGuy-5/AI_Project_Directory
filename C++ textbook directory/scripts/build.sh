#!/bin/bash
set -e

echo "Building C++ Textbook PDF with Pandoc..."
# Concatenate chapters 1 through 14
CHAPTERS=$(ls src/markdown/Chapter_*.md | sort)

# Use pandoc to compile
pandoc -f markdown-yaml_metadata_block \
    $CHAPTERS \
    -o compiled_pdfs/Cpp_Textbook_Final.pdf \
    --pdf-engine=xelatex \
    -V geometry:"landscape,margin=0.8in" \
    -V colorlinks=true \
    --toc \
    --top-level-division=chapter -V documentclass=report

echo "Done! PDF is at compiled_pdfs/Cpp_Textbook_Final.pdf"

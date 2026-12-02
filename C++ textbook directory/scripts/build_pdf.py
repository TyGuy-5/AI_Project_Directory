#!/usr/bin/env python3
"""
Clean Markdown -> XeLaTeX -> PDF builder for the C++ Textbook.
Compiles src/markdown/Chapter_*.md into compiled_pdfs/Cpp_Textbook_Final.pdf
without requiring external pandoc.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MD_DIR = ROOT / "src" / "markdown"
OUT_TEX = ROOT / "src" / "latex" / "Cpp_Textbook_Clean.tex"
OUT_PDF = ROOT / "compiled_pdfs" / "Cpp_Textbook_Final.pdf"

LATEX_PREAMBLE = r"""\documentclass[11pt,letterpaper]{report}
\usepackage[margin=0.85in]{geometry}
\usepackage{fontspec}
\usepackage{amsmath,amssymb}
\usepackage{xcolor}
\usepackage{fancyvrb}
\usepackage{hyperref}
\usepackage{parskip}

\hypersetup{
    colorlinks=true,
    linkcolor=blue!60!black,
    urlcolor=blue!60!black
}

\title{\textbf{C++ Systems \& Scientific Computing}\\
\large From Silicon Logic to Unitary Manifolds}
\author{Tyler Celotta}
\date{\today}

\begin{document}
\maketitle
\tableofcontents
\newpage
"""

LATEX_POSTAMBLE = "\n\\end{document}\n"

_SPECIAL_CHARS = {
    "\\": r"\textbackslash{}",
    "&": r"\&",
    "%": r"\%",
    "$": r"\$",
    "#": r"\#",
    "_": r"\_",
    "{": r"\{",
    "}": r"\}",
    "~": r"\textasciitilde{}",
    "^": r"\textasciicircum{}",
}


def escape_latex(text: str) -> str:
    return "".join(_SPECIAL_CHARS.get(ch, ch) for ch in text)


def format_inline(text: str) -> str:
    """Convert inline markdown (code, math, bold, italic) to safe LaTeX."""
    tokens: list[str] = []

    def stash(latex_frag: str) -> str:
        idx = len(tokens)
        tokens.append(latex_frag)
        return f"\x00TOK{idx}\x00"

    # 1. Inline code `...`
    text = re.sub(
        r"`([^`]+)`",
        lambda m: stash(r"\texttt{" + escape_latex(m.group(1)) + "}"),
        text,
    )
    # 2. Inline math \(...\) and $...$
    text = re.sub(r"\\\((.+?)\\\)", lambda m: stash(r"\(" + m.group(1) + r"\)"), text)
    text = re.sub(r"(?<!\$)\$(?!\$)([^$\n]+?)(?<!\$)\$(?!\$)", lambda m: stash("$" + m.group(1) + "$"), text)

    # 3. Bold **...** and italic *...*
    text = re.sub(
        r"\*\*(.+?)\*\*",
        lambda m: stash(r"\textbf{" + escape_latex(m.group(1)) + "}"),
        text,
    )
    text = re.sub(
        r"(?<!\*)\*([^*]+?)\*(?!\*)",
        lambda m: stash(r"\textit{" + escape_latex(m.group(1)) + "}"),
        text,
    )

    escaped = escape_latex(text)
    for idx in range(len(tokens) - 1, -1, -1):
        escaped = escaped.replace(f"\x00TOK{idx}\x00", tokens[idx])
    return escaped


def md_to_latex(md_text: str) -> str:
    lines = md_text.splitlines()
    out: list[str] = []
    in_code = False
    in_math = False
    list_stack: list[str] = []

    math_buf: list[str] = []

    def close_lists():
        while list_stack:
            env = list_stack.pop()
            out.append(f"\\end{{{env}}}")

    for line in lines:
        stripped = line.strip()

        # Fenced code blocks
        if stripped.startswith("```"):
            close_lists()
            if not in_code:
                in_code = True
                out.append(r"\begin{Verbatim}[fontsize=\small,frame=single]")
            else:
                in_code = False
                out.append(r"\end{Verbatim}")
            continue

        if in_code:
            out.append(line)
            continue

        # Display math blocks $$ ... $$ or \[ ... \]
        if stripped in ("$$", r"\[", r"\]"):
            close_lists()
            if not in_math:
                in_math = True
                math_buf = []
            else:
                in_math = False
                joined = "\n".join(math_buf)
                if re.search(r"\\begin\{(align|equation|gather|multline)", joined):
                    out.append(joined)
                else:
                    out.append(r"\[" + "\n" + joined + "\n" + r"\]")
                math_buf = []
            continue

        if stripped.startswith("$$") and stripped.endswith("$$") and len(stripped) > 4:
            close_lists()
            inner = stripped[2:-2]
            if re.search(r"\\begin\{(align|equation|gather|multline)", inner):
                out.append(inner)
            else:
                out.append(r"\[" + inner + r"\]")
            continue

        if in_math:
            math_buf.append(line)
            continue

        # Headings
        if stripped.startswith("# "):
            close_lists()
            out.append(r"\chapter{" + format_inline(stripped[2:].strip()) + "}")
            continue
        if stripped.startswith("## "):
            close_lists()
            out.append(r"\section{" + format_inline(stripped[3:].strip()) + "}")
            continue
        if stripped.startswith("### "):
            close_lists()
            out.append(r"\subsection{" + format_inline(stripped[4:].strip()) + "}")
            continue
        if stripped.startswith("#### "):
            close_lists()
            out.append(r"\subsubsection{" + format_inline(stripped[5:].strip()) + "}")
            continue

        # Horizontal rule
        if stripped in ("---", "***", "___"):
            close_lists()
            out.append(r"\par\noindent\rule{\textwidth}{0.4pt}\par")
            continue

        # Unordered list
        m_ul = re.match(r"^[-*]\s+(.+)$", stripped)
        if m_ul:
            if not list_stack or list_stack[-1] != "itemize":
                close_lists()
                list_stack.append("itemize")
                out.append(r"\begin{itemize}")
            out.append(r"  \item " + format_inline(m_ul.group(1)))
            continue

        # Ordered list
        m_ol = re.match(r"^\d+\.\s+(.+)$", stripped)
        if m_ol:
            if not list_stack or list_stack[-1] != "enumerate":
                close_lists()
                list_stack.append("enumerate")
                out.append(r"\begin{enumerate}")
            out.append(r"  \item " + format_inline(m_ol.group(1)))
            continue

        if not stripped:
            close_lists()
            out.append("")
            continue

        close_lists()
        out.append(format_inline(line))

    close_lists()
    if in_code:
        out.append(r"\end{Verbatim}")
    if in_math:
        out.append(r"\]")
    return "\n".join(out)


def main() -> int:
    chapters = sorted(MD_DIR.glob("Chapter_*.md"))
    if not chapters:
        raise FileNotFoundError(f"No Chapter_*.md files found in {MD_DIR}")

    body_parts = []
    for ch in chapters:
        body_parts.append(f"% === {ch.name} ===")
        body_parts.append(md_to_latex(ch.read_text(encoding="utf-8", errors="replace")))

    full_tex = LATEX_PREAMBLE + "\n\n".join(body_parts) + LATEX_POSTAMBLE
    OUT_TEX.parent.mkdir(parents=True, exist_ok=True)
    OUT_TEX.write_text(full_tex, encoding="utf-8")
    print(f"Generated LaTeX: {OUT_TEX} ({len(chapters)} chapters)")

    xelatex = shutil.which("xelatex") or "/Library/TeX/texbin/xelatex"
    if not Path(xelatex).exists():
        raise FileNotFoundError("xelatex not found")

    with tempfile.TemporaryDirectory() as tmpdir:
        for pass_num in (1, 2):
            proc = subprocess.run(
                [xelatex, "-interaction=nonstopmode", f"-output-directory={tmpdir}", str(OUT_TEX)],
                capture_output=True,
                text=True,
                timeout=120,
            )
            if proc.returncode != 0:
                print(proc.stdout[-2000:])
                print(proc.stderr[-1000:])
                return proc.returncode
            print(f"XeLaTeX pass {pass_num}/2 succeeded.")

        built_pdf = Path(tmpdir) / f"{OUT_TEX.stem}.pdf"
        OUT_PDF.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(built_pdf, OUT_PDF)
        print(f"Built PDF: {OUT_PDF} ({OUT_PDF.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

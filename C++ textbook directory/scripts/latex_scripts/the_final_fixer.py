
import re

def fix_latex_document(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Add necessary packages and comment out missing ones
    if r'\usepackage{amsmath}' not in content:
        packages = r'''
\usepackage{amsmath}
\usepackage{amssymb}
\usepackage{tikz}
%\usepackage{circuitikz}
%\usepackage{algorithm}
%\usepackage{algpseudocode}
\usepackage{booktabs}
'''
        content = content.replace(r'\usepackage{xcolor}', r'\usepackage{xcolor}' + packages)
        content = content.replace(r'\usepackage{circuitikz}', '')
        content = content.replace(r'\usepackage{algorithm}', '')
        content = content.replace(r'\usepackage{algpseudocode}', '')


    # Define lstlisting style for C++
    if 'lstdefinestyle{cpp}' not in content:
        cpp_style = r'''
\definecolor{codegreen}{rgb}{0,0.6,0}
\definecolor{codegray}{rgb}{0.5,0.5,0.5}
\definecolor{codepurple}{rgb}{0.58,0,0.82}
\definecolor{backcolour}{rgb}{0.95,0.95,0.92}

\lstdefinestyle{cpp}{
    backgroundcolor=\color{backcolour},
    commentstyle=\color{codegreen},
    keywordstyle=\color{magenta},
    numberstyle=\tiny\color{codegray},
    stringstyle=\color{codepurple},
    basicstyle=\ttfamily\footnotesize,
    breakatwhitespace=false,
    breaklines=true,
    captionpos=b,
    keepspaces=true,
    language=C++,
    numbers=left,
    numbersep=5pt,
    showspaces=false,
    showstringspaces=false,
    showtabs=false,
    tabsize=2
}
\lstset{style=cpp}
'''
        content = content.replace(r'\hypersetup{', cpp_style + r'\hypersetup{')

    # Fix \subsubsection markdown bolding
    content = re.sub(r'\\subsubsection{\s*\*\*(.*?)\*\*\s*}', r'\\subsubsection{\1}', content)

    # Fix environments inside verbatim
    content = re.sub(r'\\begin{verbatim}\s*\\begin{equation}(.*?)\\end{equation}\s*\\end{verbatim}', r'\\begin{equation}\1\\end{equation}', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{figure}.*?\\\end{figure})\s*\\end{verbatim}', r'\1', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{circuitikz}.*?\\\end{circuitikz})\s*\\end{verbatim}', r'%\1', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*\\documentclass{article}.*?(\\begin{algorithm}.*?\\\end{algorithm}).*?\\end{document}\s*\\end{verbatim}', r'%\1', flags=re.DOTALL)

    # Convert C++ verbatim blocks to lstlisting
    content = re.sub(r'\\begin{verbatim}(.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    # Undo for the ASCII art
    content = re.sub(r'\\begin{lstlisting}\s*\+---', r'\\begin{verbatim}\n+---', content)
    content = content.replace('---+\n\\end{lstlisting}', '---+\n\\end{verbatim}')

    # Fix incorrect escapes and math modes
    content = re.sub(r'\\textbackslash{}\\(.*?)\\textbackslash{}\\\)', r'$\1$', content)
    content = re.sub(r'\\textbackslash{}\\\((.*?)\\textbackslash{}\\\ \\]', r'[\1]', flags=re.DOTALL)
    content = re.sub(r'\\textbackslash{}\\[(.*?)(?:\\label{.*?})?\\textbackslash{}\\]', r'[\1\2]', flags=re.DOTALL)
    
    # General cleanup for escapes
    content = content.replace(r'\\textit{', '_')
    content = re.sub(r'(\w)\\}(\w)', r'\1_\2', content)
    content = re.sub(r'(\w)\\\}(\\w)', r'\1}_\\2', content) # for things like memory_order_acq_rel}
    content = content.replace(r'@\{', r'{')
    content = content.replace(r'\}@', r'}')

    # Specific replacements for common errors
    content = content.replace('STACK\_SIZE', 'STACK_SIZE')
    content = content.replace('std::unique_ptr', r'std::unique\_ptr')
    content = content.replace('std::shared_ptr', r'std::shared\_ptr')
    content = content.replace('memory_order', r'memory\_order')
    content = content.replace('thread_local', r'thread\_local')
    content = content.replace('std::span', r'std::span')
    
    # Remove redundant titles
    content = re.sub(r'\\subsection{(.*?)}\s*\\textbf{\1}(?:\s*\\textbf{.*?})?\s*\\textit{.*?}', r'\\subsection{\1}', content)

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    # It's safer to write to a new file
    fix_latex_document('full_latex_document.tex', 'fixed_latex_document.tex')

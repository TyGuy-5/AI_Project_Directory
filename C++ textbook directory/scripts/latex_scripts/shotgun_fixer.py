
import re

def shotgun_fix(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Add packages and comment out missing ones
    content = content.replace(r'\usepackage{xcolor}', r'''\usepackage{xcolor}
\usepackage{amsmath}
\usepackage{amssymb}
\usepackage{tikz}
%\usepackage{circuitikz}
%\usepackage{algorithm}
%\usepackage{algpseudocode}
\usepackage{booktabs}''')

    # Define lstlisting style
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

    # Fix titles and formatting
    content = re.sub(r'\\subsection\{(.*?)\}\\s*\\textbf\{\1\}(?:\\s*\\textbf\{.*?\})?\s*\\textit\{.*?\}', r'\\subsection{\1}', content)
    content = re.sub(r'\\subsubsection\{\\s*\*\*(.*?)\\*\*\\s*\}', r'\\subsubsection{\1}', content)

    # Fix environments
    content = re.sub(r'\\begin{verbatim}\\s*\\begin{equation}(.*?)\\end{equation}\\s*\\end{verbatim}', r'\\begin{equation}\1\\end{equation}', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\\s*(\\begin{figure}.*?\\end{figure})\\s*\\end{verbatim}', r'\1', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\\s*(\\begin{circuitikz}.*?\\end{circuitikz})\\s*\\end{verbatim}', r'%\1', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\\s*\\documentclass{article}.*?(\\begin{algorithm}.*?\\end{algorithm}).*?\\end{document}\\s*\\end{verbatim}', r'%\1', flags=re.DOTALL)
    
    # Change C++ verbatim to lstlisting
    content = re.sub(r'\\begin{verbatim}(\\s*// C\+\+23.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}(\\s*#include.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', flags=re.DOTALL)
    
    # Fix escapes
    content = re.sub(r'\\textbackslash\{\}\\(.*?)\\textbackslash\{\}\\)', r'$\1$', content)
    content = re.sub(r'\\textbackslash\{\}\\\((.*?)\\textbackslash\{\}\\]', r'[\1]', flags=re.DOTALL)
    
    content = content.replace('\\textit{', '_')
    content = content.replace('\\}', '_')
    content = content.replace('@\\{', '{')
    content = content.replace('\\}@', '}')
    content = content.replace('\\{', '{')
    content = content.replace('}', '}')
    
    # Replace all remaining verbatim with lstlisting as a broad measure
    content = content.replace(r'\begin{verbatim}', r'\begin{lstlisting}')
    content = content.replace(r'\end{verbatim}', r'\end{lstlisting}')
    # But protect the one ASCII art diagram
    content = re.sub(r'\begin{lstlisting}\s*\+---', r'\begin{verbatim}
+---', content)
    content = content.replace('--+\n\end{lstlisting}', '--+\n\end{verbatim}')

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    shotgun_fix('fresh_latex_document.tex', 'shotgun_fixed_document.tex')

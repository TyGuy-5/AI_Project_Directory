
import re

def fix_latex_document(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Add necessary packages
    if r'\usepackage{amsmath}' not in content:
        packages = r'''
\usepackage{amsmath}
\usepackage{amssymb}
\usepackage{tikz}
\usepackage{circuitikz}
\usepackage{algorithm}
\usepackage{algpseudocode}
\usepackage{booktabs}
'''
        content = content.replace(r'\usepackage{xcolor}', r'\usepackage{xcolor}' + packages)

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

    # Fix verbatim blocks around equations
    content = re.sub(r'\\begin{verbatim}\s*\\begin{equation}\s*(.*?)\s*\\end{equation}\s*\\end{verbatim}', r'\\begin{equation}\1\\end{equation}', content, flags=re.DOTALL)

    # Fix verbatim around tikzpicture
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{figure}.*?\\end{figure})\s*\\end{verbatim}', r'\1', content, flags=re.DOTALL)

    # Fix verbatim around circuitikz
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{circuitikz}.*?\\end{circuitikz})\s*\\end{verbatim}', r'\1', content, flags=re.DOTALL)

    # Fix verbatim around algorithm that contains a full document
    content = re.sub(r'\\begin{verbatim}\s*\\documentclass{article}.*?\\begin{algorithm}(.*?)\\end{algorithm}.*?\\end{document}\s*\\end{verbatim}', r'\\begin{algorithm}\1\\end{algorithm}', content, flags=re.DOTALL)

    # General C++ code blocks from verbatim to lstlisting
    content = re.sub(r'\\begin{verbatim}\s*(// C\+\+23.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(#include.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(requires.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(int arr\[100\].*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(void modify\(T& data\).*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(auto ptr.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(alignas\(32\).*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(ScopedStack.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(tsx.*?end_transaction.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(lock cmpxchg8b.*?)\\end{verbatim}', r'\\begin{lstlisting}[language=assembly]\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(BEGIN_TRANSACTION.*?COMMIT_TRANSACTION.*?)\\end{verbatim}', r'\\begin{lstlisting}[language=assembly]\1\\end{lstlisting}', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(template <typename T>.*?\{ a \+ b \};.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)

    # Fix incorrect escapes and math modes
    content = content.replace(r'\\{\}', r'{}')
    content = re.sub(r'\\textbackslash\{\}(.*?)\\textbackslash\{\}', r'$\1$', content)
    content = re.sub(r'\\textbackslash\{[\s*(.*?)\s*\\textbackslash\{]}', r'[ \1 ]', content, flags=re.DOTALL)

    # General cleanup for escapes
    content = content.replace(r'\_ptr', '_ptr')
    content = content.replace(r'\_t', '_t')
    content = content.replace(r'\_v', '_v')
    content = content.replace(r'\textit{', '_')
    content = content.replace(r'\}', '_')
    content = content.replace(r'\{', '{')
    content = content.replace(r'\}', '}')
    content = content.replace(r'@\{', r'{')
    content = content.replace(r'\}@', r'}')

    # Remove redundant titles
    content = re.sub(r'\\subsection{(.*?)}\s*\\textbf{\1}(\s*\\textbf{.*?})?\s*\\textit{.*?}', r'\\subsection{\1}', content)

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    fix_latex_document('full_latex_document.tex', 'fixed_full_latex_document.tex')

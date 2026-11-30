import re

def fix_latex_document(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Add necessary packages if they are not there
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

    # Define lstlisting style for C++ if not there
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

    # Fix \subsubsection markdown bolding: **text** -> text
    content = re.sub(r'\\subsubsection{\s*\*\*(.*?)\*\*\s*}', r'\\subsubsection{\1}', content)

    # Fix verbatim blocks around equations
    content = re.sub(r'\\begin{verbatim}\s*\\begin{equation}(.*?)\end{equation}\s*\\end{verbatim}', r'\\begin{equation}\1\\end{equation}', content, flags=re.DOTALL)

    # Fix verbatim around figures and other environments
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{figure}.*?\\end{figure})\s*\\end{verbatim}', r'\1', content, flags=re.DOTALL)
    content = re.sub(r'\\begin{verbatim}\s*(\\begin{circuitikz}.*?\\end{circuitikz})\s*\\end{verbatim}', r'\1', content, flags=re.DOTALL)

    # Handle nested documents for algorithm blocks
    content = re.sub(r'\\begin{verbatim}\s*\\documentclass{article}.*?\\begin{algorithm}(.*?)\\end{algorithm}.*?\\end{document}\s*\\end{verbatim}', r'\\begin{algorithm}\1\\end{algorithm}', content, flags=re.DOTALL)

    # Convert C++ verbatim blocks to lstlisting
    cpp_code_patterns = [
        r'// C\+\+23.*',
        r'#include.*',
        r'requires\s*\(.*',
        r'int arr\\[100\\] Holton.*',
        r'void modify\(T& data\).*',
        r'auto ptr = std::make_unique.*',
        r'alignas\(32\).*',
        r'ScopedStack.*',
        r'template <typename T>.*',
        r'\{\s*t\s*\} -> std::same_as<T>;.*',
        r'class GPIO.*',
        r'class Buffer.*',
        r'class DMABuffer.*',
        r'class CriticalSection.*',
        r'class AutoLock.*',
        r'void transfer\(.*',
        r'struct HardwareDeleter.*',
        r'concept ResourceHandle.*',
        r'suspend_always\(\).*'
    ]
    for pattern in cpp_code_patterns:
        content = re.sub(r'\\begin{verbatim}\s*(' + pattern + r'.*?)\\end{verbatim}', r'\\begin{lstlisting}\1\\end{lstlisting}', content, flags=re.DOTALL)

    # Assembly-like code
    asm_code_patterns = [
        r'lock cmpxchg8b.*',
        r'BEGIN_TRANSACTION.*',
        r'tsx.*'
    ]
    for pattern in asm_code_patterns:
         content = re.sub(r'\\begin{verbatim}\s*(' + pattern + r'.*?)\\end{verbatim}', r'\\begin{lstlisting}[language=assembly]\1\\end{lstlisting}', content, flags=re.DOTALL)

    # Fix incorrect math escapes: \{...\} -> $...$ and \[[...]] -> \[...\ ]
    content = re.sub(r'\\textbackslash\{\}(.*?)\\textbackslash\{\}', r'$\1$', content)
    content = re.sub(r'\\textbackslash\{\}\[(.*?)\\textbackslash\{\}\]', r'[\1]', content, flags=re.DOTALL)

    # General cleanup for mistaken escapes
    content = content.replace(r'\_ptr', '_ptr')
    content = content.replace(r'\_t', '_t')
    content = content.replace(r'\_v', '_v')
    content = content.replace(r'\textit{', '_')
    content = content.replace(r'\}', '_')
    content = content.replace(r'\{', '{')
    content = content.replace(r'\}', '}')
    content = content.replace(r'@\{', '{')
    content = content.replace(r'\}@', '}')
    content = content.replace(r'\\', '\') # General guard

    # Remove redundant titles
    content = re.sub(r'\\subsection{(.*?)}\s*\\textbf{\1}(?:\s*\\textbf{.*?})?\s*\\textit{.*?}', r'\\subsection{\1}', content)
    
    # Final sanity checks
    content = content.replace(r'\\begin{lstlisting}\n\\begin{verbatim}', r'\\begin{lstlisting}')
    content = content.replace(r'\\end{verbatim}\n\\end{lstlisting}', r'\\end{lstlisting}')


    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    fix_latex_document('full_latex_document.tex', 'fixed_full_latex_document.tex')
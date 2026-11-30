s/\usepackage{xcolor}/\usepackage{xcolor}
\usepackage{amsmath}
\usepackage{amssymb}
\usepackage{tikz}
%\usepackage{circuitikz}
%\usepackage{algorithm}
%\usepackage{algpseudocode}
\usepackage{booktabs}/
g s/\subsubsection{\**\(.*?\)\**}/\subsubsection{\1}/g
s/\begin{verbatim}\s*\begin{equation}(.*)\end{equation}\s*\end{verbatim}/\begin{equation}\1\end{equation}/g
s/\text{Clock Period} = T = \max(\text{Logic Delay}, \text{Cell Delay}, \text{Clock Skew})/\begin{equation*}
\text{Clock Period} = T = \max(\text{Logic Delay}, \text{Cell Delay}, \text{Clock Skew})
\end{equation*}/g
s/\text{CPI} = 1 + \frac{S}{N} + \frac{H}{N}/\begin{equation*}
\text{CPI} = 1 + \frac{S}{N} + \frac{H}{N}
\end{equation*}/g
s/\textbackslash{}\(.*\)\textbackslash{}
/$
\1
$
/g
s/\textbackslash{}[.*]/[
\1
]/g
s/\textit{/_/g
s/}/_/g
s/@/{/{/g
s/}/@/}/g
s/\texttt{call \\textit{\\}cxa\\textit{\\}begin\\textit{\\}cleanup}}}/\texttt{call \_cxa\_begin\_cleanup}/g

import re

def fix_bold_subsubsections(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # Fix \subsubsection markdown bolding
    content = re.sub(r'\\subsubsection{\s*\**(.*?)\**\s*}', r'\\subsubsection{\1}', content)

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(content)

if __name__ == '__main__':
    fix_bold_subsubsections('full_latex_document.tex', 'full_latex_document.tex')

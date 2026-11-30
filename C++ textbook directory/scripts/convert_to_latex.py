import os
import subprocess
import pandas as pd

# Configuration
# Place this script in your main project folder (e.g., M4_Project)
input_folder = "."  # Script looks in the current folder for .md files
report_csv = "M4_Mission_Report.xlsx - Sheet1.csv"
output_tex = "M4_Final_Mission_Manual.tex"

def convert_md_to_latex():
    # 1. Load the Mission Report Data for the Appendix
    try:
        df = pd.read_csv(report_csv)
        # Professional-grade LaTeX table generation
        report_table = df.to_latex(index=False, caption="M4 Mission Performance Metrics", label="tab:mission_report")
    except Exception as e:
        report_table = f"% Warning: Could not load CSV: {e}"

    # 2. Define LaTeX Preamble for a professional "Book" layout
    latex_content = [
        "\\documentclass[11pt,oneside]{book}",
        "\\usepackage[utf8]{inputenc}",
        "\\usepackage{amsmath, amssymb}", # Essential for your mathematical proofs
        "\\usepackage{listings}",       # Handles the C++23 code blocks
        "\\usepackage{booktabs}",       # Enhances the Mission Report table
        "\\usepackage{graphicx}",
        "\\usepackage{hyperref}",       # Creates a clickable Table of Contents
        "\\title{M4 System: Silicon Logic to Unitary Theorem}",
        "\\author{Mission Control}",
        "\\date{\\today}",
        "\\begin{document}",
        "\\maketitle",
        "\\tableofcontents",
        "\\chapter*{Mission Performance Summary}",
        report_table
    ]

    # 3. Gather and Sort Markdown Files
    files = sorted([f for f in os.listdir(input_folder) if f.endswith('.md')])
    print(f"Found {len(files)} chapters. Starting perfected conversion...")

    for filename in files:
        file_path = os.path.join(input_folder, filename)
        
        # KEY FIX: The '--from markdown-yaml_metadata_block' flag
        # This tells Pandoc to ignore any text that looks like YAML metadata headers
        result = subprocess.run(
            ['pandoc', file_path, '-t', 'latex', '--mathjax', 
             '--from', 'markdown-yaml_metadata_block'], 
            capture_output=True, 
            text=True
        )
        
        if result.returncode == 0:
            latex_content.append(f"\n% --- Source File: {filename} ---\n")
            latex_content.append(result.stdout)
            print(f"Successfully processed: {filename}")
        else:
            print(f"FAILED: {filename}. Error: {result.stderr}")

    latex_content.append("\\end{document}")

    # 4. Write final output
    with open(output_tex, "w") as f:
        f.write("\n".join(latex_content))
    
    print(f"\nPerfected LaTeX file saved as: {output_tex}")

if __name__ == "__main__":
    convert_md_to_latex()

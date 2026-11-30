import glob
import os

for filepath in glob.glob("src/markdown/Chapter_*.md"):
    with open(filepath, 'r') as f:
        content = f.read()
    
    # Replace \( and \) with $
    content = content.replace(r'\(', '$')
    content = content.replace(r'\)', '$')
    
    # Replace \[ and \] with $$
    content = content.replace(r'\[', '$$')
    content = content.replace(r'\]', '$$')
    
    with open(filepath, 'w') as f:
        f.write(content)

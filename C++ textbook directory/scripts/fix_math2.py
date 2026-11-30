import glob
import re

for filepath in glob.glob("src/markdown/Chapter_*.md"):
    with open(filepath, 'r') as f:
        content = f.read()
    
    # Fix inline math spaces: $ \tau $ -> $\tau$
    # We have to be careful with $$
    
    # First temporarily replace $$ with a token
    content = content.replace('$$', '@@BLOCKMATH@@')
    
    # Now fix inline $
    content = re.sub(r'\$\s+([^\$]*?)\s+\$', r'$\1$', content)
    content = re.sub(r'\$\s+([^\$]*?)\$', r'$\1$', content)
    content = re.sub(r'\$([^\$]*?)\s+\$', r'$\1$', content)
    
    # Put $$ back
    content = content.replace('@@BLOCKMATH@@', '$$')
    
    with open(filepath, 'w') as f:
        f.write(content)


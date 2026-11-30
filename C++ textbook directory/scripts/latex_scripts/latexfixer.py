import re

def repair_latex_structure(input_file, output_file):
    with open(input_file, 'r', encoding='utf-8') as f:
        content = f.read()

    # --- Fix 1: Balance Verbatim Environments ---
    # The issue is likely that closing ``` were converted to \begin{verbatim}
    # We will toggle them: Open -> Close -> Open -> Close
    
    # We split by the tag to process them sequentially
    parts = re.split(r'(\\begin\{verbatim\})', content)
    
    new_content_parts = []
    is_inside_verbatim = False
    
    for part in parts:
        if part == r'\begin{verbatim}':
            if is_inside_verbatim:
                # We are already inside, so this "begin" should actually be an "end"
                new_content_parts.append(r'\end{verbatim}')
                is_inside_verbatim = False
            else:
                # We are outside, so this is a valid start
                new_content_parts.append(r'\begin{verbatim}')
                is_inside_verbatim = True
        else:
            # Just text content
            new_content_parts.append(part)
            # Check if the content itself contains an \end{verbatim} (rare but possible if some were correct)
            if r'\end{verbatim}' in part:
                is_inside_verbatim = False

    fixed_content = "".join(new_content_parts)

    # --- Fix 2: Close Orphaned Environments at End of File ---
    # We track the stack of environments
    lines = fixed_content.splitlines()
    env_stack = []
    final_lines = []
    
    # Regex to detect environments
    env_begin_re = re.compile(r'\\begin\{([a-zA-Z0-9\*]+)\}')
    env_end_re = re.compile(r'\\end\{([a-zA-Z0-9\*]+)\}')
    
    # Environments that must be closed before a section break
    list_envs = {'itemize', 'enumerate', 'description', 'list'}

    for line in lines:
        # Check for start
        for match in env_begin_re.finditer(line):
            env_name = match.group(1)
            # We don't track verbatim here because we handled it above (and regex on it is tricky)
            if env_name != 'verbatim':
                env_stack.append(env_name)
        
        # Check for end
        for match in env_end_re.finditer(line):
            env_name = match.group(1)
            if env_name != 'verbatim':
                if env_stack and env_stack[-1] == env_name:
                    env_stack.pop()
                # Else: mismatched end (ignore for now or handle)

        # Heuristic: If we hit a new section, close any open list environments
        if line.strip().startswith(r'\section') or line.strip().startswith(r'\chapter'):
            while env_stack and env_stack[-1] in list_envs:
                closing_env = env_stack.pop()
                final_lines.append(f'\\end{{{closing_env}}}')

        final_lines.append(line)

    # --- Fix 3: Final Document Closure ---
    # Close any remaining environments in the stack
    while env_stack:
        env = env_stack.pop()
        final_lines.append(f'\\end{{{env}}}')

    # Ensure \end{document} exists
    full_text = "\n".join(final_lines)
    if r'\end{document}' not in full_text:
        full_text += '\n\n\\end{document}'

    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(full_text)

    print(f"Repaired file saved to: {output_file}")

# Run the repair
repair_latex_structure('V9_final.tex', 'V9_repaired.tex')
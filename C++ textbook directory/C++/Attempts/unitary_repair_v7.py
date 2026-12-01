import subprocess
import time
import os
import datetime
from dataclasses import dataclass

# ==============================================================================
# MISSION CONFIGURATION
# ==============================================================================
@dataclass
class MissionMetrics:
    start_time: float = time.time()
    sections_completed: int = 0
    total_watts_est: float = 0.0 
    AVG_WATTAGE = 35.0 

metrics = MissionMetrics()
OUTPUT_DIR = "The_Unitary_Manifold_Final"
if not os.path.exists(OUTPUT_DIR): os.makedirs(OUTPUT_DIR)

# ==============================================================================
# THE SUB-SECTION MANIFOLD (The "Flesh-Out" Map)
# ==============================================================================
# We define the specific atomic units of the textbook here.
SECTIONS_MAP = [
    {
        "chapter_title": "Unit I - Ch 1: Silicon Foundations",
        "subsections": [
            "1.1 The Physicality of Memory: Gates, Voltage, and The Address Bus",
            "1.2 CPU Architecture: The Instruction Pipeline and Branch Prediction",
            "1.3 The Compiler Contract: How C++ Maps Symbols to Assembly",
            "1.4 Zero-Cost Abstractions: The C++23 Paradigm Shift"
        ]
    },
    {
        "chapter_title": "Unit II - Ch 2: Linear Algebra & Eigen",
        "subsections": [
            "2.1 The Geometry of Data: Vectors as Physical Manifolds",
            "2.2 Expression Templates: Lazy Evaluation and Cache Locality",
            "2.3 Solving Sparse Systems: Conjugate Gradient Derivations",
            "2.4 Numerical Stability: Floating Point Errors in Scientific Computing"
        ]
    }
]

# ==============================================================================
# THE ROBUST CLI CONNECTOR (Fixed for Large Prompts)
# ==============================================================================
def call_gemini_robust(prompt):
    """
    Feeds the prompt via STDIN to avoid shell argument length limits.
    """
    start = time.time()
    try:
        # We use Popen to PIPE the prompt into the CLI standard input
        process = subprocess.Popen(
            ["gemini"], 
            stdin=subprocess.PIPE, 
            stdout=subprocess.PIPE, 
            stderr=subprocess.PIPE,
            text=True
        )
        # Verify directory exists before scavenging
        scavenge_text = ""
        if os.path.exists("./C++ personal practice"):
            scavenge_text = "CONTEXT: Scan the current directory for student code patterns."

        full_payload = f"{scavenge_text}\n{prompt}"
        
        # This sends the text and waits for response
        stdout, stderr = process.communicate(input=full_payload)
        
        if process.returncode != 0:
            print(f"\n[CLI ERROR]: {stderr}")
            return None

        if not stdout.strip():
            print(f"\n[WARNING]: Gemini returned empty text. Stderr: {stderr}")
            return None

        metrics.total_watts_est += (metrics.AVG_WATTAGE * ((time.time() - start) / 3600))
        return stdout

    except Exception as e:
        print(f"\n[PYTHON EXCEPTION]: {e}")
        return None

# ==============================================================================
# THE PROMPT ENGINE (Pedagogical Rigor)
# ==============================================================================
def get_deep_prompt(chapter, section):
    return f"""
    IDENTITY: Jerry Shurman, Senior C++ Architect & Physics Professor.
    TASK: Write Section "{section}" for the chapter "{chapter}".
    
    CONSTRAINTS:
    - LENGTH: Minimum 1,200 words. (Do not summarize).
    - LEVEL: Advanced Undergraduate / Graduate Engineering.
    - TONE: Rigorous, Hardware-Aware, Non-Coy.

    MANDATORY CONTENT LAYERS:
    1. THE SILICON REALITY: Explain the register/cache impact of this concept. 
       (e.g., "This vtable lookup causes a pipeline stall").
    2. THE MATHEMATICAL DERIVATION: Show the math (LaTeX) behind the logic.
    3. THE CODE: Full C++23 implementation. No "snippets"—complete classes.
       
    4. PITFALLS: A "Common Misconceptions" sidebar.

    Output the content in Markdown format immediately.
    """

# ==============================================================================
# EXECUTION LOOP
# ==============================================================================
print("--- INITIALIZING REPAIR PROTOCOL V7 ---")
print(f"Target Directory: {os.path.abspath(OUTPUT_DIR)}")

for entry in SECTIONS_MAP:
    chapter_title = entry["chapter_title"]
    safe_filename = chapter_title.replace(" ", "_").replace(":", "").replace("-", "") + ".md"
    full_path = os.path.join(OUTPUT_DIR, safe_filename)
    
    print(f"\n>>> PROCESSING: {chapter_title}")
    
    # Check if we can append or need to overwrite
    mode = "w"
    
    with open(full_path, mode) as f:
        f.write(f"# {chapter_title}\n\n")

    for sub in entry["subsections"]:
        print(f"    ...Authoring {sub} ", end="", flush=True)
        
        # 1. Generate
        content = call_gemini_robust(get_deep_prompt(chapter_title, sub))
        
        # 2. Verify
        if content:
            # 3. Write
            with open(full_path, "a") as f:
                f.write(f"## {sub}\n\n{content}\n\n---\n")
            
            print(f"[SUCCESS] ({len(content)} chars)")
            metrics.sections_completed += 1
            # Rate limit kindness
            time.sleep(2) 
        else:
            print("[FAILED] - Retrying in 5 seconds...")
            time.sleep(5)
            # Simple 1-time retry
            content = call_gemini_robust(get_deep_prompt(chapter_title, sub))
            if content:
                with open(full_path, "a") as f:
                    f.write(f"## {sub}\n\n{content}\n\n---\n")
                print(f"[SUCCESS ON RETRY]")
            else:
                print("[FATAL] - Skipping section.")
                with open("DEBUG_LOG.txt", "a") as log:
                    log.write(f"Failed to generate {sub}\n")

print(f"\n--- MISSION COMPLETE ---")
print(f"Energy Used: {metrics.total_watts_est:.4f} Wh")
print(f"Files saved in: {OUTPUT_DIR}")
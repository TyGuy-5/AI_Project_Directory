import subprocess
import time
import os
import datetime
from dataclasses import dataclass

# ==============================================================================
# MISSION METRICS
# ==============================================================================
@dataclass
class MissionMetrics:
    start_time: float = time.time()
    chapters_completed: int = 0
    total_watts_est: float = 0.0 
    AVG_WATTAGE = 35.0 

metrics = MissionMetrics()
OUTPUT_DIR = "The_Unitary_Manifold_V6"
if not os.path.exists(OUTPUT_DIR): os.makedirs(OUTPUT_DIR)

# ==============================================================================
# THE SUB-SECTION MANIFOLD (Ensuring Depth)
# ==============================================================================
# We define the SUB-SECTIONS here to force the AI to write them individually.
# This prevents the "high school essay" summary effect.
SECTIONS = [
    {
        "title": "Unit I, Ch 1: Silicon Foundations",
        "subsections": [
            "1.1 The Physicality of Memory: Gates, Voltage, and Address Space",
            "1.2 CPU Architecture: Instruction Pipelines and Branch Prediction",
            "1.3 C++23 Paradigms: Modules and The End of Header Files",
            "1.4 Hardware Manifestation: How the Compiler Maps Code to Registers"
        ]
    },
    {
        "title": "Unit II, Ch 2: Linear Algebra & Eigen",
        "subsections": [
            "2.1 The Geometry of Tensors: Vector Spaces as Physical Manifolds",
            "2.2 Expression Templates: The 'Lazy Evaluation' Performance Secret",
            "2.3 Solving Sparse Systems: Conjugate Gradient and LU Decomposition",
            "2.4 Numerical Stability: Precision Trade-offs in Scientific Computing"
        ]
    }
]

# ==============================================================================
# THE "FLESHING-OUT" PROMPT ENGINE
# ==============================================================================
def get_deep_section_prompt(title, subsection):
    return f"""
    IDENTITY: Jerry Shurman, Senior Architect & Physics Professor.
    MISSION: Author Section {subsection} for the textbook '{title}'.
    
    TEXTBOOK-LEVEL CONSTRAINTS:
    - TARGET LENGTH: 1,500 words for this SUB-SECTION alone.
    - RIGOR: Assume the reader has zero C++ experience but is a Mathematical Genius.
    - NON-COYNESS: Do not summarize. Derive every conclusion from the hardware/logic.
    
    REQUIRED ELEMENTS:
    1. THE SILICON LAYER: Explain how this logic physically moves electrons in the CPU/RAM.
    2. THE SYMBOLIC LAYER: Provide exhaustive C++23 code using 'import std;' and 'std::print'.
    3. PITFALL SIDEBAR: A box titled 'The Beginner’s Trap' addressing a common mistake.
    4. WORKED DERIVATION: A step-by-step mathematical proof of the algorithm used.
    5. IMAGE ANCHORS: Describe exactly what a diagram should show (e.g., "An L1 Cache Line visualization").

    SCAVENGE: Reference 'C++ Core Guidelines.pdf' to justify why your approach is 'Safe'.
    """

def call_gemini(prompt):
    cmd = ["gemini", "-p", prompt]
    start = time.time()
    result = subprocess.run(cmd, capture_output=True, text=True)
    metrics.total_watts_est += (metrics.AVG_WATTAGE * ((time.time() - start) / 3600))
    return result.stdout

# ==============================================================================
# EXECUTION: THE RECURSIVE BUILD
# ==============================================================================
for chapter in SECTIONS:
    chapter_content = f"# {chapter['title']}\n\n"
    
    for sub in chapter['subsections']:
        print(f"[{datetime.datetime.now().strftime('%H:%M')}] Fleshing out: {sub}")
        
        # We generate each sub-section as a standalone deep-dive
        sub_text = call_gemini(get_deep_section_prompt(chapter['title'], sub))
        chapter_content += f"## {sub}\n\n{sub_text}\n\n---\n"
    
    # Save the combined, massive chapter
    filename = chapter['title'].replace(" ", "_").replace(",", "").replace(":", "") + ".md"
    with open(os.path.join(OUTPUT_DIR, filename), "w") as f:
        f.write(chapter_content)
    
    metrics.chapters_completed += 1

print(f"--- MISSION COMPLETE. Energy used: {metrics.total_watts_est:.4f} Wh ---")
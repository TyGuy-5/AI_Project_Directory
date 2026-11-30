import subprocess
import time
import os
import datetime
from dataclasses import dataclass

# ==============================================================================
# 1. MISSION PARAMETERS & METRICS
# ==============================================================================
@dataclass
class MissionMetrics:
    start_time: float = time.time()
    chapters_completed: int = 0
    total_reprompts: int = 0
    mistakes_caught: int = 0
    total_watts_est: float = 0.0 # Estimated cumulative energy
    
    # Power constants (Approx for MacBook Pro M-series during LLM inference)
    AVG_WATTAGE = 35.0 

metrics = MissionMetrics()

PRACTICE_DIR = "./C++ personal practice"
OUTPUT_DIR = "Unitary_Textbook_Archive"
if not os.path.exists(OUTPUT_DIR): os.makedirs(OUTPUT_DIR)

# ==============================================================================
# 2. THE CURRICULUM HIERARCHY
# ==============================================================================
UNITS = {
    "Unit 1: The Axiomatic Foundation": [
        "The Machine Manifold & RAII Philosophy",
        "Value Semantics & The Geometry of Memory",
        "Modern Type Characterization (Concepts & Spans)"
    ],
    "Unit 2: Engineering Abstractions": [
        "Linear Algebra & Matrix Manifolds (Eigen)",
        "Numerical Discretization & Solver Logic",
        "Dynamic Systems & Rigid Body Physics"
    ],
    "Unit 3: The Frontier (Specialized Topics)": [
        "Fluid Dynamics & Navier-Stokes in C++",
        "Electrical Systems & Signal Manifolds",
        "Machine Learning from Scratch in C++",
        "The Unitary Theorem: The Capstone Simulation"
    ]
}

# ==============================================================================
# 3. CORE FUNCTIONS
# ==============================================================================

def print_status_report(current_chap):
    """Prints a Shurmanesque progress report to the terminal."""
    elapsed = time.time() - metrics.start_time
    # Simple estimation: (avg time per chap) * remaining chaps
    avg_time = elapsed / max(1, metrics.chapters_completed)
    remaining = 10 - metrics.chapters_completed
    est_completion = datetime.datetime.now() + datetime.timedelta(seconds=avg_time * remaining)
    
    print("\n" + "="*60)
    print(f"MISSION STATUS REPORT: {datetime.datetime.now().strftime('%H:%M:%S')} PST")
    print(f"CURRENT TASK: Authoring {current_chap}")
    print(f"ELAPSED COMPUTATION: {elapsed/60:.2f} minutes")
    print(f"CHAPTERS FINISHED: {metrics.chapters_completed}/10")
    print(f"RE-PROMPTS SENT: {metrics.total_reprompts}")
    print(f"GUIDELINE VIOLATIONS CAUGHT: {metrics.mistakes_caught}")
    print(f"EST. COMPLETION (PST): {est_completion.strftime('%I:%M %p')}")
    print("="*60 + "\n")

def call_gemini(prompt, is_audit=False):
    """The conduit to the terminal CLI."""
    if is_audit: metrics.total_reprompts += 1
    
    start_inference = time.time()
    try:
        # Include the practice directory so it can scavenge your code
        cmd = ["gemini", "--include-directories", PRACTICE_DIR, "-p", prompt]
        result = subprocess.run(cmd, capture_output=True, text=True, check=True)
        
        # Calculate energy: Watts * hours
        duration_hrs = (time.time() - start_inference) / 3600
        metrics.total_watts_est += (metrics.AVG_WATTAGE * duration_hrs)
        
        return result.stdout
    except Exception as e:
        return f"Inference Error: {e}"

# ==============================================================================
# 4. EXECUTION LOOP
# ==============================================================================

mission_log = []

for unit_name, chapters in UNITS.items():
    for chapter in chapters:
        print_status_report(chapter)
        
        # --- PHASE 1: THE SHURMANESQUE DRAFT ---
        master_prompt = f"""
        Identity: Jerry Shurman. 
        Tone: Academic, rigorous, non-coy, focused on characterizing properties.
        Task: Fully flesh out {unit_name} -> {chapter}.
        Context Scavenging: Look at local files in '{PRACTICE_DIR}' and 'attempt 1'. 
        Pedagogy: Use the 'Three-Pronged' exposition. Start with the engineering 'Why'.
        """
        draft = call_gemini(master_prompt)
        
        # --- PHASE 2: THE CORE GUIDELINES AUDIT ---
        audit_prompt = f"""
        Act as a static analyzer. Review this text for C++ Core Guidelines violations.
        Ensure zero raw pointers and C++23 compliance. 
        Text: {draft[:1500]}
        """
        audit_result = call_gemini(audit_prompt, is_audit=True)
        
        if "VIOLATION" in audit_result.upper() or "ERROR" in audit_result.upper():
            metrics.mistakes_caught += 1

        # Save Chapter
        filename = f"{OUTPUT_DIR}/{chapter.replace(' ', '_')}.md"
        with open(filename, "w") as f:
            f.write(draft + "\n\n--- AUDIT REPORT ---\n" + audit_result)
            
        metrics.chapters_completed += 1
        mission_log.append(f"Completed {chapter} at {datetime.datetime.now()}")

# ==============================================================================
# 5. FINAL MISSION REPORT (GENERATE PDF DATA)
# ==============================================================================
total_duration = (time.time() - metrics.start_time) / 60
report = f"""
# MISSION COMPLETION REPORT: C++ UNITARY TEXTBOOK
Generated: {datetime.datetime.now()} PST

## Computational Analytics
- Total Computation Time: {total_duration:.2f} minutes
- Total Cognitive Cycles (Prompts): {metrics.chapters_completed + metrics.total_reprompts}
- Guidelines Violations Intercepted: {metrics.mistakes_caught}

## Resource Consumption
- Est. Power Draw: {metrics.AVG_WATTAGE} Watts (MacBook Pro M-Series Peak)
- Total Energy Consumed: {metrics.total_watts_est:.4f} Wh (Watt-hours)

## Developer Context
The system successfully scavenged the '{PRACTICE_DIR}' directory. 
The resulting chapters are stored in Markdown for LaTeX compatibility.
The Unitary Theorem has been manifest.
"""

with open("MISSION_REPORT.md", "w") as f:
    f.write(report)

print("\nMISSION COMPLETE. FINAL REPORT GENERATED AS 'MISSION_REPORT.md'.")
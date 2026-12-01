import subprocess
import time
import os

# ==============================================================================
# 1. THE TOPOLOGY OF THE ENVIRONMENT
# ==============================================================================
# We define our local workspace. The script is permitted to "scavenge" your 
# practice code to tailor the textbook to your current progress.
PRACTICE_DIR = "./C++_personal_practice"
ATTEMPT_DIR = os.path.join(PRACTICE_DIR, "attempt_1")
OUTPUT_DIR = "The_Unitary_C++_Textbook"

for d in [OUTPUT_DIR]:
    if not os.path.exists(d): os.makedirs(d)

# Grounding Files
CORE_DOCS = [
    "C++ Core Guidelines.pdf",
    "Info about C++ Textbook Generation.pdf",
    "Prompt Engineering.pdf"
]

# ==============================================================================
# 2. THE CURRICULUM HIERARCHY
# ==============================================================================
# We structure the book as a nested manifold: Unit -> Chapter -> Section.
UNITS = {
    "Unit I: The Ground-Up Foundations": [
        "Chapter 1: The Machine Logic & RAII Philosophy",
        "Chapter 2: Modern Types, Spans, and Memory Safety",
        "Chapter 3: Functional Abstractions & Ranges"
    ],
    "Unit II: The Engineering Core": [
        "Chapter 4: Matrix Algebra & Eigen",
        "Chapter 5: Numerical Analysis & Solver Architecture",
        "Chapter 6: Physics Systems & Rigid Body Dynamics"
    ],
    "Unit III: Specialized Disciplines": [
        "Chapter 7: CFD & Fluid Dynamics modeling",
        "Chapter 8: Machine Learning from Scratch in C++",
        "Chapter 9: The Unitary Theorem: Real-time Interactive Simulation"
    ]
}

def call_gemini(prompt):
    """The conduit to the Gemini CLI."""
    try:
        # We include the 'practice' directory in the CLI context 
        # so it 'sees' your 'attempt 1' files.
        cmd = ["gemini", "--include-directories", PRACTICE_DIR, "-p", prompt]
        result = subprocess.run(cmd, capture_output=True, text=True, check=True)
        return result.stdout
    except Exception as e:
        return f"Error in execution: {e}"

# ==============================================================================
# 3. THE MASTER EXECUTION LOOP
# ==============================================================================
print("--- BEGINNING THE SHURMANESQUE GENERATION ---")

# We maintain a 'running memory' string to prevent context drift.
memory_buffer = "Initial context: Student is starting from ground up."

for unit_title, chapters in UNITS.items():
    print(f"\nConstructing {unit_title}...")
    
    for chapter in chapters:
        print(f"  > Authoring {chapter}...")
        
        # THE BEEFED META-PROMPT
        # This prompt is the 'instructional mandate' for the CLI.
        instructional_prompt = f"""
        ROLE: You are the Master C++ Architect, writing in the pedagogical style of Jerry Shurman.
        TASK: Write the full text for {unit_title}: {chapter}.
        
        CONTEXT SCAVENGING:
        Look inside the folder 'C++_personal_practice' and 'attempt_1'. 
        Incorporate lessons or fix patterns found in the student's practice code.
        
        STYLE GUIDES (The Six Laws):
        1. NON-COYNESS: State the engineering motivation BEFORE the definition.
        2. THREE-PRONGED EXPOSITION: 
           - Geometric Intuition ([Image of...])
           - Symbolic Rigor (C++23 Code)
           - Linguistic Slogans (Memorable hooks)
        3. CHARACTERIZATION: Explain what an object DOES before how it is built.
        4. WARMUP STRATEGY: Use notation that rigs the logic for future advanced chapters.
        5. PEDAGOGICAL TRANSPARENCY: Speak to the student about 'startup costs' in abstraction.
        6. THE UNITARY THEOREM: Frame this chapter as a preconfiguration for Chapter 9's Simulation Engine.

        CURRENT PROGRESS MEMORY: {memory_buffer[-1000:]}
        
        Produce 3,500 words of rigorous, academic text with worked exercises.
        """

        # Step A: Generate
        chapter_content = call_gemini(instructional_prompt)
        
        # Step B: Proofread & Self-Correct (The Chain of Thought)
        proofread_prompt = f"""
        Review the following text for {chapter}. 
        Cross-reference against 'C++ Core Guidelines.pdf'.
        Rewrite any code using raw pointers into Smart Pointers.
        Ensure 'import std;' is used.
        
        TEXT: {chapter_content[:2000]}...
        """
        verified_content = call_gemini(proofread_prompt)

        # Step C: Update Buffer & Save
        filename = f"{OUTPUT_DIR}/{chapter.replace(' ', '_')}.md"
        with open(filename, "w") as f:
            f.write(chapter_content + "\n\n--- VERIFICATION PASS ---\n" + verified_content)
        
        # Update memory for the next chapter's coherence
        memory_buffer += f"\nFinished {chapter}. Established classes and slogans."
        
        print(f"  > Saved {filename}")
        time.sleep(5)

print("\n--- MISSION COMPLETE: THE TEXTBOOK IS MANIFESTED ---")
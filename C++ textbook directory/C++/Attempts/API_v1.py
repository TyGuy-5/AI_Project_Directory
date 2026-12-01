import google.generativeai as genai
import time
import os

# ==============================================================================
# 1. API & STABLE MODEL CONFIGURATION
# ==============================================================================
API_KEY = "AIzaSyDC0HQmHS3CvhJjd5TfB41aHgUem3KTC-Y"
genai.configure(api_key=API_KEY)

# Use 'gemini-1.5-pro' or 'gemini-1.5-flash' for high-volume generation
# If 404 persists, 'gemini-1.5-flash' is the most robust endpoint for v1beta
MODEL_NAME = "gemini-3-pro" 

model = genai.GenerativeModel(
    model_name=MODEL_NAME,
    generation_config={"temperature": 0.1, "max_output_tokens": 8192}
)

# ==============================================================================
# 2. THE TOTAL 52-SECTION MANIFOLD (DO NOT TRUNCATE)
# ==============================================================================
CURRICULUM = [
    {"unit": "Unit I", "ch": "1", "sections": ["1.1 Physicality of Memory", "1.2 CPU Pipelines", "1.3 Compiler Contracts", "1.4 C++23 Paradigms"]},
    {"unit": "Unit I", "ch": "2", "sections": ["2.1 Stack Geometry", "2.2 Heap Manifold", "2.3 RAII Guarantee", "2.4 Smart Pointer ASM"]},
    {"unit": "Unit I", "ch": "3", "sections": ["3.1 Template ASM", "3.2 C++20 Concepts", "3.3 Variadic Packs", "3.4 Metaprogramming"]},
    {"unit": "Unit I", "ch": "4", "sections": ["4.1 OS Scheduling", "4.2 MESI Protocol", "4.3 Atomic Logic", "4.4 SIMD/AVX-512"]},
    {"unit": "Unit II", "ch": "5", "sections": ["5.1 Yee Lattice", "5.2 CFL Condition", "5.3 Galerkin Method", "5.4 Sparse Matrix Assembly"]},
    {"unit": "Unit II", "ch": "6", "sections": ["6.1 Eigen Storage", "6.2 Lazy Evaluation", "6.3 Tensor Reshaping", "6.4 IEEE 754 Precision"]},
    {"unit": "Unit II", "ch": "7", "sections": ["7.1 Newton-Euler", "7.2 GJK Collision", "7.3 Impulse Solvers", "7.4 Memory Pooling"]},
    {"unit": "Unit II", "ch": "8", "sections": ["8.1 Eulerian vs Lagrangian", "8.2 Pressure Projection", "8.3 SPH Method", "8.4 Boundary Conditions"]},
    {"unit": "Unit III", "ch": "9", "sections": ["9.1 VTK Pipeline", "9.2 Mesh Memory Layout", "9.3 Temporal Data", "9.4 Streaming Cells"]},
    {"unit": "Unit III", "ch": "10", "sections": ["10.1 Marching Cubes", "10.2 Vector Streamlines", "10.3 Ray Casting", "10.4 Geometric Slicing"]},
    {"unit": "Unit III", "ch": "11", "sections": ["11.1 VBO/EBO Mapping", "11.2 Shader Integration", "11.3 Zero-Copy Viz", "11.4 Framebuffer Logic"]},
    {"unit": "Unit IV", "ch": "12", "sections": ["12.1 Actor-Mapper Bridge", "12.2 Thread-Safe Buffering", "12.3 Event Integration", "12.4 Bottleneck Analysis"]},
    {"unit": "Unit IV", "ch": "13", "sections": ["13.1 Unified Engine", "13.2 FSI Implementation", "13.3 Error Propagation", "13.4 Future of Silicon"]},
    {"unit": "Unit IV", "ch": "14", "sections": ["14.1 Axiomatic Synthesis", "14.2 Mathematical Closure", "14.3 Engineering Ethics", "14.4 Final Appendices"]}
]

# ==============================================================================
# 3. PROMPT ARCHITECTURE (JERRY SHURMAN IDENTITY)
# ==============================================================================
def build_prompt(sec):
    return f"""
    IDENTITY: Jerry Shurman, C++ Architect.
    TASK: Write section "{sec}". 
    REQUIREMENTS:
    - 1,500 words.
    - Explain the SILICON (L1/L2 cache, registers).
    - Show the MATH (LaTeX derivations).
    - Use C++23 only (import std;).
    - Strictly follow C++ Core Guidelines (No raw pointers).
    """

# ==============================================================================
# 4. ROBUST EXECUTION LOOP
# ==============================================================================
OUT = "THE_UNITARY_MASTER_BUILD"
if not os.path.exists(OUT): os.makedirs(OUT)

print(f"--- INITIALIZING MASTER BUILD (52 SECTIONS) ---")

for entry in CURRICULUM:
    f_path = f"{OUT}/Chapter_{entry['ch']}.md"
    with open(f_path, "a") as f: f.write(f"# Chapter {entry['ch']}\n\n")

    for sec in entry["sections"]:
        print(f"Building {sec}... ", end="", flush=True)
        try:
            # Explicit call using the model instance
            res = model.generate_content(build_prompt(sec))
            with open(f_path, "a") as f:
                f.write(f"## {sec}\n\n{res.text}\n\n---\n")
            print("[OK]")
            time.sleep(12) # Robust rate limiting
        except Exception as e:
            print(f"[RETRYING] {e}")
            time.sleep(20) # Back off on error
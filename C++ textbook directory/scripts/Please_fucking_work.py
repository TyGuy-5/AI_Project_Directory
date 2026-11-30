import os
import time
import datetime
from dataclasses import dataclass

# UPDATED IMPORT LOGIC
try:
    from google import genai
    from google.genai import types
except ImportError:
    print("!!! ERROR: SDK not found. Run: pip install -U google-genai")
    exit()

# ==============================================================================
# 1. AUTHENTICATION & MISSION METRICS
# ==============================================================================
API_KEY = "AIzaSyDC0HQmHS3CvhJjd5TfB41aHgUem3KTC-Y"
client = genai.Client(api_key=API_KEY)
MODEL_ID = "gemini-2.5-flash"

@dataclass
class MissionMetrics:
    start_time: float = time.time()
    chapters_completed: int = 0
    mistakes_caught: int = 0
    total_watts_est: float = 0.0 
    AVG_WATTAGE = 35.0  # M-Series MacBook Pro Avg Power

metrics = MissionMetrics()

# ==============================================================================
# 2. THE COMPLETE 52-SECTION MANIFOLD (CHAPTERS 1-14)
# ==============================================================================
CURRICULUM = [
    {"ch": "01", "title": "Silicon Logic", "secs": ["1.1 Physicality of Memory", "1.2 CPU Pipelines", "1.3 Compiler Contracts", "1.4 C++23 Paradigms"]},
    {"ch": "02", "title": "Ownership", "secs": ["2.1 Stack Geometry", "2.2 Heap Manifold", "2.3 RAII Guarantee", "2.4 Smart Pointer ASM"]},
    {"ch": "03", "title": "Templates", "secs": ["3.1 Template ASM", "3.2 C++20 Concepts", "3.3 Variadic Packs", "3.4 Metaprogramming"]},
    {"ch": "04", "title": "Concurrency", "secs": ["4.1 OS Scheduling", "4.2 MESI Protocol", "4.3 Atomic Logic", "4.4 SIMD AVX-512"]},
    {"ch": "05", "title": "Discretization", "secs": ["5.1 Yee Lattice", "5.2 CFL Condition", "5.3 Galerkin Method", "5.4 Sparse Matrix Assembly"]},
    {"ch": "06", "title": "Eigen Algebra", "secs": ["6.1 Eigen Storage", "6.2 Lazy Evaluation", "6.3 Tensor Reshaping", "6.4 IEEE 754 Precision"]},
    {"ch": "07", "title": "Rigid Bodies", "secs": ["7.1 Newton-Euler", "7.2 GJK Collision", "7.3 Impulse Solvers", "7.4 Memory Pooling"]},
    {"ch": "08", "title": "Navier-Stokes", "secs": ["8.1 Eulerian vs Lagrangian", "8.2 Pressure Projection", "8.3 SPH Method", "8.4 Boundary Conditions"]},
    {"ch": "09", "title": "VTK Core", "secs": ["9.1 Pipeline Architecture", "9.2 Mesh Memory Layout", "9.3 Temporal Data", "9.4 Streaming Cells"]},
    {"ch": "10", "title": "Field Viz", "secs": ["10.1 Marching Cubes", "10.2 Vector Streamlines", "10.3 Ray Casting", "10.4 Geometric Slicing"]},
    {"ch": "11", "title": "GPU Interaction", "secs": ["11.1 VBO EBO Mapping", "11.2 Shader Integration", "11.3 Zero-Copy Viz", "11.4 Framebuffer Logic"]},
    {"ch": "12", "title": "Synthesis", "secs": ["12.1 Actor-Mapper Bridge", "12.2 Thread-Safe Buffering", "12.3 Event Integration", "12.4 Bottleneck Analysis"]},
    {"ch": "13", "title": "Capstone", "secs": ["13.1 Unified Engine", "13.2 Fluid-Structure Interaction", "13.3 Error Propagation", "13.4 Post-Script C++26"]},
    {"ch": "14", "title": "The Unitary Theorem", "secs": ["14.1 Axiomatic Synthesis", "14.2 Mathematical Closure", "14.3 Engineering Ethics", "14.4 Appendices"]}
]

# ==============================================================================
# 3. CORE GENERATION & AUDIT LOGIC
# ==============================================================================
def call_gemini_api(prompt, is_audit=False):
    """Interfaces with Gemini 2.5 Flash for high-token output."""
    config = types.GenerateContentConfig(
        temperature=0.1 if not is_audit else 0.3,
        max_output_tokens=65536 if not is_audit else 2048,
        system_instruction="You are Jerry Shurman, a rigorous engineering professor. You use C++23 and LaTeX math."
    )
    
    start = time.time()
    response = client.models.generate_content(
        model=MODEL_ID,
        contents=prompt,
        config=config
    )
    
    # Calculate energy usage
    duration_hrs = (time.time() - start) / 3600
    metrics.total_watts_est += (metrics.AVG_WATTAGE * duration_hrs)
    
    return response.text

def get_author_prompt(chapter, section):
    return f"""
    TASK: Write an exhaustive 1,500-word academic section titled "{section}" for the chapter "{chapter}".
    REQUIREMENTS:
    - SILICON: Explain L1/L2 cache, branch prediction, and memory alignment.
    - MATH: Include rigorous LaTeX derivations for all algorithms.
    - CODE: Provide modern C++23 blocks using 'import std;' and 'std::span'.
    - GUIDELINES: Strictly NO raw pointers or 'new/delete' keywords.
    """

# ==============================================================================
# 4. EXECUTION LOOP
# ==============================================================================
OUTPUT_DIR = "The_Unitary_Manifold_MASTER"
AUDIT_DIR = os.path.join(OUTPUT_DIR, "Technical_Audits")
os.makedirs(AUDIT_DIR, exist_ok=True)

print("--- INITIALIZING THE UNITARY ARCHITECT ---")

for item in CURRICULUM:
    chap_title = item['title']
    safe_chap_name = f"Chapter_{item['ch']}_{chap_title.replace(' ', '_')}"
    path = os.path.join(OUTPUT_DIR, f"{safe_chap_name}.md")
    
    with open(path, "w", encoding="utf-8") as f:
        f.write(f"# Chapter {item['ch']}: {chap_title}\n\n")

    for section in item['secs']:
        timestamp = datetime.datetime.now().strftime('%I:%M %p')
        print(f"[{timestamp}] Architecting {section}... ", end="", flush=True)
        
        try:
            # 1. Generate Section
            content = call_gemini_api(get_author_prompt(chap_title, section))
            
            # 2. Run Technical Audit
            audit_prompt = f"AUDIT: Analyze for C++ Core Guideline violations (raw pointers). TEXT: {content[:3000]}"
            audit_result = call_gemini_api(audit_prompt, is_audit=True)
            
            # 3. Save Files
            with open(path, "a", encoding="utf-8") as f:
                f.write(f"## {section}\n\n{content}\n\n---\n")
                
            safe_sec_name = section.replace(" ", "_").replace(".", "_")
            audit_path = os.path.join(AUDIT_DIR, f"{safe_sec_name}_audit.log")
            with open(audit_path, "w", encoding="utf-8") as f:
                f.write(audit_result)
            
            # 4. Update Metrics
            metrics.chapters_completed += 1
            if "VIOLATION" in audit_result.upper():
                metrics.mistakes_caught += 1
                print("[AUDIT ALERT] ", end="")
            
            print("[SUCCESS]")
            time.sleep(2) # Brief pause for rate limits
            
        except Exception as e:
            print(f"[FAILED] {e}")
            time.sleep(10)

# ==============================================================================
# 5. FINAL MISSION REPORT
# ==============================================================================
total_time = (time.time() - metrics.start_time) / 60
print(f"\n--- MISSION COMPLETE ---")
print(f"Total Sections: {metrics.chapters_completed}")
print(f"Violations Caught: {metrics.mistakes_caught}")
print(f"Energy Consumed: {metrics.total_watts_est:.4f} Wh")
print(f"Total Runtime: {total_time:.2f} minutes")
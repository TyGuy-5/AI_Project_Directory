import os
import time
import datetime
import ollama
import psutil
import pandas as pd
from tqdm import tqdm
from dataclasses import dataclass, asdict

# ==============================================================================
# 1. CONFIGURATION & HARDWARE MONITOR
# ==============================================================================
MODEL_ID = "GriffithsShurman"
CONTEXT_LIMIT = 32768
OUTPUT_DIR = "Unitary_Textbook_Local_Production"
XLSX_REPORT = "Mission_Report_Final.xlsx"

os.makedirs(OUTPUT_DIR, exist_ok=True)

def get_system_stress():
    """Captures current hardware utilization."""
    cpu_pct = psutil.cpu_percent(interval=None)
    mem_pct = psutil.virtual_memory().percent
    # Attempt to get temperature (Supported primarily on Linux/macOS with specific drivers)
    temp = "N/A"
    if hasattr(psutil, "sensors_temperatures"):
        temps = psutil.sensors_temperatures()
        if 'coretemp' in temps:
            temp = f"{temps['coretemp'][0].current}°C"
    return cpu_pct, mem_pct, temp

# ==============================================================================
# 2. THE TOTAL CURRICULUM (52 SECTIONS)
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
# 3. GENERATION ENGINE
# ==============================================================================
report_data = []

def run_task(prompt, system_prompt):
    """Executes a call to local Ollama instance."""
    start = time.time()
    response = ollama.chat(
        model=MODEL_ID,
        messages=[
            {'role': 'system', 'content': system_prompt},
            {'role': 'user', 'content': prompt}
        ],
        options={'temperature': 0.1, 'num_ctx': CONTEXT_LIMIT}
    )
    duration = time.time() - start
    return response['message']['content'], duration

def get_engineering_prompt(ch, sec):
    return f"""
    WRITING ASSIGNMENT: Section "{sec}" for Chapter "{ch}".
    
    REQUIRED CONTENT:
    - SILICON: Describe the hardware level (registers, cache latency, or memory fences).
    - MATHEMATICS: Formal LaTeX derivations of relevant algorithms or physics.
    - C++23: Complete, compilable code using 'import std;' and 'std::span'.
    - AUDIT: Zero raw pointers, zero 'new/delete', zero C-style arrays.
    
    Target Length: 1,500 words of technical engineering depth.
    """

# ==============================================================================
# 4. EXECUTION LOOP WITH PROGRESS BAR
# ==============================================================================
total_secs = sum(len(item['secs']) for item in CURRICULUM)
pbar = tqdm(total=total_secs, desc="Building Manifold", unit="sec")

print(f"\n--- INITIALIZING LOCAL PRODUCTION (Context: {CONTEXT_LIMIT}) ---")

for item in CURRICULUM:
    ch_num = item['ch']
    ch_title = item['title']
    safe_name = f"Chapter_{ch_num}_{ch_title.replace(' ', '_')}.md"
    file_path = os.path.join(OUTPUT_DIR, safe_name)
    
    with open(file_path, "w", encoding="utf-8") as f:
        f.write(f"# Chapter {ch_num}: {ch_title}\n\n")

    for section in item['secs']:
        cpu, mem, temp = get_system_stress()
        
        # 1. Content Generation
        content, duration = run_task(
            get_engineering_prompt(ch_title, section),
            "You are a Senior Systems Architect and Numerical Analyst. Write with extreme technical rigor."
        )
        
        # 2. Audit Phase
        audit_text, _ = run_task(
            f"AUDIT: Identify C++ Core Guideline violations in this text: {content[:2000]}",
            "You are a C++ Safety Auditor. Return 'CLEAN' or 'VIOLATION: [details]'"
        )
        
        # 3. Save and Log
        with open(file_path, "a", encoding="utf-8") as f:
            f.write(f"## {section}\n\n{content}\n\n---\n")
        
        report_data.append({
            "Timestamp": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
            "Chapter": ch_num,
            "Section": section,
            "Duration_Sec": round(duration, 2),
            "CPU_Load_Pct": cpu,
            "RAM_Usage_Pct": mem,
            "Temp": temp,
            "Audit_Status": "CLEAN" if "CLEAN" in audit_text.upper() else "VIOLATION_DETECTED"
        })
        
        pbar.update(1)
        # Thermal Throttling Safety: Pause if CPU usage is too high
        if cpu > 95:
            time.sleep(5)

pbar.close()

# ==============================================================================
# 5. FINAL MISSION REPORT (XLSX)
# ==============================================================================
df = pd.DataFrame(report_data)
df.to_excel(XLSX_REPORT, index=False)

print(f"\n--- MISSION COMPLETE ---")
print(f"Textbook Location: {OUTPUT_DIR}")
print(f"Mission Report Saved: {XLSX_REPORT}")
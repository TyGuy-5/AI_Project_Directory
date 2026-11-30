import os
import time
import datetime
import subprocess
import ollama
from ollama import Client
import psutil
import pandas as pd
from tqdm import tqdm
from dataclasses import dataclass

# ==============================================================================
# 1. HARDENED CONFIGURATION
# ==============================================================================
MODEL_ID = "GriffithsShurman:latest"
CONTEXT_LIMIT = 16384  # Stable sweet spot for 10GB models on 16GB/32GB Macs
OUTPUT_DIR = "Unitary_Textbook_Production"
XLSX_REPORT = "Mission_Forensics_Report.xlsx"

# GATING THRESHOLDS
CPU_THRESHOLD = 92.0    # % CPU usage before throttling
MIN_RAM_GB = 3.0        # GB of Free RAM required to start a section
RESET_EVERY_N = 3       # Hard reset Ollama every 3 sections to flush KV cache

# Initialize Shielded Client (No Timeout)
shielded_client = Client(host='http://localhost:11434', timeout=None)

os.makedirs(OUTPUT_DIR, exist_ok=True)

@dataclass
class HardwareSnap:
    cpu: float
    ram_free: float
    ram_pct: float

# ==============================================================================
# 2. THE CONTEXT CLEARING UTILITIES
# ==============================================================================

def get_hardware_status():
    cpu_pct = psutil.cpu_percent(interval=1.0)
    mem = psutil.virtual_memory()
    return HardwareSnap(cpu_pct, mem.available / (1024**3), mem.percent)

def reset_ollama_engine():
    """Hard-resets the Ollama process to clear the MacBook's Unified Memory."""
    print(f"\n[!] PROACTIVE FLUSH: Purging memory and restarting Ollama...")
    try:
        # 1. Kill any existing zombie processes
        subprocess.run(["killall", "-9", "ollama"], capture_output=True)
        time.sleep(3)
        
        # 2. Restart Ollama in the background
        subprocess.Popen(["ollama", "serve"], 
                         stdout=subprocess.DEVNULL, 
                         stderr=subprocess.DEVNULL)
        
        # 3. Wait for the server to wake up
        time.sleep(8)
        print("[SUCCESS] Unified Memory Purged. Engine Ready.")
    except Exception as e:
        print(f"[ERROR] Could not restart Ollama: {e}")

# ==============================================================================
# 3. CURRICULUM & UTILITIES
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

def check_if_exists(filepath, section_name):
    if not os.path.exists(filepath): return False
    with open(filepath, 'r', encoding='utf-8') as f:
        return f"## {section_name}" in f.read()

def perform_generation(ch_title, sec_name):
    sys_msg = "You are a Senior Systems Architect. Use C++23 (import std;) and rigorous LaTeX math."
    prompt = f"Write an exhaustive, 1,500-word engineering section on '{sec_name}' for chapter '{ch_title}'. Analyze silicon behavior, include LaTeX proofs, and C++23 code."
    
    start = time.time()
    response = shielded_client.chat(
        model=MODEL_ID,
        messages=[{'role': 'system', 'content': sys_msg}, {'role': 'user', 'content': prompt}],
        options={
            'num_ctx': CONTEXT_LIMIT, 
            'temperature': 0.1,
            'keep_alive': 0  # Forces immediate RAM release after response
        }
    )
    return response['message']['content'], time.time() - start

# ==============================================================================
# 4. MAIN PRODUCTION LOOP
# ==============================================================================
report_log = []
total_tasks = sum(len(c['secs']) for c in CURRICULUM)
pbar = tqdm(total=total_tasks, desc="Production Progress")
sections_since_reset = 0

print(f"\n--- MISSION START: ZERO-STATE TITANIUM ---")

for ch in CURRICULUM:
    file_name = f"Chapter_{ch['ch']}_{ch['title'].replace(' ', '_')}.md"
    path = os.path.join(OUTPUT_DIR, file_name)
    
    if not os.path.exists(path):
        with open(path, "w", encoding="utf-8") as f:
            f.write(f"# {ch['title']}\n\n")

    for sec in ch['secs']:
        # 1. Resume Check
        if check_if_exists(path, sec):
            pbar.update(1)
            continue

        # 2. Periodic Hard Reset
        if sections_since_reset >= RESET_EVERY_N:
            reset_ollama_engine()
            sections_since_reset = 0

        # 3. Hardware Guard
        stats = get_hardware_status()
        while stats.ram_free < MIN_RAM_GB or stats.cpu > CPU_THRESHOLD:
            print(f"\n[!] Guard Active: {stats.ram_free:.1f}GB RAM Free. Cooling 15s...")
            time.sleep(15)
            stats = get_hardware_status()

        # 4. Generation
        try:
            content, duration = perform_generation(ch['title'], sec)
            with open(path, "a", encoding="utf-8") as f:
                f.write(f"## {sec}\n\n{content}\n\n---\n")
            
            report_log.append({
                "Timestamp": datetime.datetime.now().strftime("%H:%M"),
                "Chapter": ch['ch'], "Section": sec, 
                "Seconds": round(duration, 2), "CPU_%": stats.cpu, "RAM_Free": round(stats.ram_free, 2)
            })
            
            sections_since_reset += 1
            pbar.update(1)
            
        except Exception as e:
            print(f"\n[ERROR] Connection lost or crash: {e}. Resetting engine...")
            reset_ollama_engine()
            time.sleep(10)

pbar.close()

# 5. Final Report
if report_log:
    pd.DataFrame(report_log).to_excel(XLSX_REPORT, index=False)
    print(f"\nMission Report Saved: {XLSX_REPORT}")

print(f"--- BUILD COMPLETE ---")
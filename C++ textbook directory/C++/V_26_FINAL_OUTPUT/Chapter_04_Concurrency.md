# Concurrency

## 4.1 OS Scheduling

**4.1 OS Scheduling**  
This section delves into the intricate mechanics of operating system scheduling, focusing on silicon-level implementation details and C++23 idioms for concurrent programming. We assume familiarity with CPU microarchitecture (e.g., out-of-order execution, speculative execution) and real-time systems.

---

### **4.1.1 Scheduling Fundamentals**  
At its core, scheduling is the OS’s mechanism for partitioning CPU time among processes/threads. The primary goal is to maximize throughput, fairness, and responsiveness while minimizing latency. Modern CPUs (Intel/AMD) employ **pipelined execution** and **superscalar architectures**, enabling concurrent instruction execution. Schedulers must account for these hardware features to avoid pipeline stalls and cache thrashing.

#### **Key Terminology**  
- **CPU Context**: A process’s state (registers, program counter, stack) saved during context switches.  
- **Quantum**: The time slice allocated to a process in Round-Robin (RR) scheduling.  
- **Load Balancer**: Distributes work across NUMA nodes to minimize cross-node latency.  

#### **Scheduler Components**  
1. **CPU Timer**: Hardware-based (e.g., x86’s TSC or ARM’s PMU) for periodic interrupts.  
2. **Runqueue**: A priority-ordered queue of ready threads (e.g., Linux’s `CFS` uses a red-black tree).  
3. **Migration Daemon**: Balances threads across CPUs to prevent overcommitment.  

---

### **4.1.2 Scheduling Algorithms**  
Silicon-level schedulers must align with CPU pipeline behavior. For instance, **CFS (Completely Fair Scheduler)** in Linux uses a virtual runtime (`vruntime`) to model fair distribution:  
```cpp
// Pseudocode for CFS fairness calculation (C++23 style)
struct Thread {
    double vruntime; // Virtual runtime
    double load;     // CPU load factor
};

double calculate_vruntime(Thread& t, double delta_time) {
    return t.vruntime + delta_time * (1.0 + t.load / 2.0); // Simplified model
}
```
The `vruntime` ensures threads with higher priority (lower `vruntime`) execute first, leveraging hardware features like **Intel’s Hyper-Threading** to maximize parallelism.

#### **Real-Time Scheduling**  
For deterministic latency (e.g., automotive systems), **Rate Monotonic Scheduling (RMS)** prioritizes tasks by period:  
```cpp
// RMS task scheduling check (C++23)
bool is_schedulable(const std::vector<double>& periods) {
    double utilization = 0.0;
    for (double p : periods) {
        utilization += 1.0 / p;
    }
    return utilization <= 3 / (1 << 2); // Critical utilization bound for n tasks
}
```
Silicon support via **watchdog timers** (e.g., ARM’s `WTIMER`) ensures tasks meet deadlines even under fault conditions.

---

### **4.1.3 Hardware-Scheduler Integration**  
Modern CPUs integrate scheduling logic into the **Memory Management Unit (MMU)** and **Cache Controller**. For example:  
- **Intel’s Resource Director Technology (RDT)** allows per-process cache allocation, reducing context switch overhead.  
- **ARM’s Big.LITTLE** architecture dynamically switches between high-performance and low-power cores based on scheduler policies.  

#### **Atomic Operations for Scheduler Integrity**  
Critical scheduler operations (e.g., updating runqueues) must be atomic to avoid race conditions. C++23’s `std::atomic` ensures thread-safe updates:  
```cpp
#include <atomic>
#include <thread>

std::atomic<std::vector<Thread>> global_runqueues; // Protected by lockless protocols

void scheduler_tick() {
    auto& rq = get_local_runqueue();
    if (!rq.empty()) {
        auto thread = rq.top(); // Red-black tree access
        thread.vruntime += getCurrentTime(); // Update virtual time
        global_runqueues.fetch_add(thread); // Atomically update global state
    }
}
```

---

### **4.1.4 Concurrency Challenges**  
#### **Cache Coherency**  
Shared data (e.g., runqueue pointers) must maintain **coherency** across NUMA nodes. Hardware solutions like **MESI protocol** reduce consistency overhead, but software must minimize false sharing.  

#### **Power Management**  
Modern CPUs (e.g., AMD’s Cool'n'Quiet) dynamically adjust core frequencies. Schedulers must balance performance with power states (`C-states`) to avoid unnecessary wake-ups.  

---

### **4.1.5 C++23 and Concurrency**  
C++23 introduces **coroutines** (`awaitable` types) for cooperative scheduling, enabling user-space schedulers:  
```cpp
#include <coroutine>
#include <queue>

struct Task {
    std::suspend_always suspender{};
    void resume() { /* Schedule next coroutine */ }
};

_Task scheduler(Task& task) {
    co_await task.suspender;
    // Execute task on the OS scheduler
}
```
This allows hybrid scheduling models, combining OS-level fairness with user-defined priorities.

---

### **4.1.6 Future Directions**  
- **Heterogeneous Scheduling**: GPUs and NPUs require specialized scheduling (e.g., NVIDIA’s `cuScheduler`).  
- **Formal Verification**: Silicon vendors (e.g., Intel’s `Verified Boot`) use theorem provers to validate scheduler invariants.  

---

### **Conclusion**  
OS scheduling is a silicon-level problem requiring deep integration between hardware (pipelines, timers) and software (atomic operations, fairness algorithms). C++23’s coroutines and concurrency primitives empower developers to build efficient, scalable systems. The next frontier lies in adaptive scheduling that learns from hardware telemetry (e.g., via `perf_events`) to optimize for latency, throughput, and energy efficiency.  

---

**References**  
1. Intel® 64 and IA-32 Architectures Optimization Reference Manual  
2. Linux Kernel Development (Butterick, 2018)  
3. Real-Time Systems Design and Analysis (Stankovic, 2000)

---
## 4.2 MESI Protocol

**4.2 MESI Protocol**  
*Concurrency in Modern Systems: Hardware-Software Interplay*  

---

### **4.2.1 Introduction to Cache Coherence**  
At the silicon level, modern processors operate at GHz frequencies, enabling parallel execution of instructions. Each core typically includes an L1/L2 cache to reduce memory latency. However, when multiple cores access shared memory locations, inconsistencies arise. For instance, if Core A writes to a cache line while Core B holds a stale copy, the system violates *visibility guarantees* (Section 3.3). The MESI protocol addresses this by enforcing *cache coherence*: ensuring all cores see a consistent view of memory.  

Silicon-level coherence protocols operate via *snooping* or *directory-based* mechanisms. Snooping protocols (e.g., MESI) flood the network with read/write requests, while directory-based protocols track ownership. MESI, a variant of snooping protocols, balances simplicity and performance, making it a cornerstone of x86 and ARM architectures.  

---

### **4.2.2 MESI State Transitions**  
MESI defines four states for each cache line: **Modified**, **Exclusive**, **Shared**, and **Invalid**. Each state reflects the line's ownership and consistency with main memory.  

#### **State Definitions**  
- **Modified (M)**: The line is *privately owned* by a core and differs from main memory. The core holding this state has exclusive write access.  
- **Exclusive (E)**: The line is *privately owned* and matches main memory. No other core has a copy.  
- **Shared (S)**: The line is *cleanly cached* by multiple cores, matching main memory.  
- **Invalid (I)**: The line is not cached or its copy is stale.  

#### **State Transitions**  
Transitions occur upon *read* or *write* requests. Figure 1 illustrates state transitions for a single cache line.  

```cpp
// C++23 conceptual model for MESI state machine
enum class MESIState { Modified, Exclusive, Shared, Invalid };

class CacheLine {
    MESIState state;
    bool dirty; // Modified or Exclusive implies dirty=true

    // Example transition: Read Miss (Remote Read Hit)
    void readMiss(const Core& core, bool isWrite) {
        if (isWrite) {
            // Invalidate other caches
            broadcast(INVALIDATE);
            state = MESIState::Modified;
        } else {
            // Read from memory
            fetchFromMemory();
            if (state == MESIState::Invalid) {
                state = MESIState::Exclusive; // Local cache wins
            } else {
                state = MESIState::Shared; // Other caches may hold valid copies
            }
        }
    }
};
```

**Figure 1: MESI State Transitions**  
| Trigger                | Current State | New State | Notes                                                                 |
|-------------------------|---------------|-----------|----------------------------------------------------------------------|
| Read Miss (Remote Hit)  | S             | S         | Other caches remain valid.                                          |
| Read Miss (Remote Miss)| I             | E         | Line is fetched and marked exclusive.                               |
| Read Miss (Remote Hit)  | E             | S         | Other caches are invalidated during fetch.                          |
| Read Miss (Remote Miss) | E             | M         | Line is modified locally.                                           |
| Write Miss             | S             | I         | Line is invalidated.                                                 |
| Write Miss             | E             | I         | Line is invalidated.                                                 |
| Write Miss             | M             | I         | Line is invalidated.                                                 |
| Read Hit               | M             | I         | Write-through to memory.                                            |
| Read Hit               | E             | E         | No change.                                                          |
| Read Hit               | S             | S         | No change.                                                          |

---

### **4.2.3 Hardware Implementation**  
Silicon-level MESI implementation relies on *snooping networks* and *directory tags*. Each core snoops all memory requests, and cache controllers use *parity bits* or *state encodings* to track line states.  

#### **Snooping Network**  
A *crossbar switch* or *bus-based* snooping network routes requests. For example, a write request from Core A to address `X` triggers:  
1. **Broadcast**: All cores send their cache line states.  
2. **Validation**: If any core has `S` or `E`, it invalidates its copy.  
3. **Write**: Core A writes to memory (write-through) or updates its cache (write-back).  

```latex
\documentclass{article}
\usepackage{amsmath}
\usepackage{booktabs}
\usepackage{algorithm}
\usepackage{algpseudocode}

\begin{document}

\begin{algorithm}[H]
\caption{MESI Snooping Protocol Flow}
\label{alg:mesi_snooping}
\begin{algorithmic}[1]
    \Function{Snoop}{Request, Address}
        \If{Request == WRITE}
            \ForAll{Cores $i$}
                \If{CacheLine[i][Address] \neq Invalid}
                    \State{CacheLine[i][Address] = Invalid}
                \EndIf
            \EndFor
            \State{Fetch from Memory}
            \State{Set Local State to Modified}
        \EndIf
        \If{Request == READ}
            \ForAll{Cores $i$}
                \If{CacheLine[i][Address] \neq Invalid}
                    \State{Record Valid Copies}
                \EndIf
            \EndFor
            \If{No Valid Copies}
                \State{Fetch from Memory}
                \State{Set Local State to Exclusive}
            \EndIf
        \EndIf
    \EndFunction
\end{algorithmic}
\end{algorithm}

\end{document}
```

#### **Directory-Based MESI**  
Some systems use a *directory table* to track states, reducing bus traffic. Each entry in the directory stores:  
- The set of cores holding valid copies.  
- The state of the cache line (M/E/S/I).  

Transitions update the directory atomically. For example, a write request updates the directory and invalidates other copies.  

---

### **4.2.4 Write Policies and Write-Back**  
MESI supports two write policies: *write-through* and *write-back*.  

- **Write-Through**: Every write updates main memory immediately. Faster but higher latency.  
- **Write-Back**: Writes are buffered in the cache until the line is evicted. Reduces memory traffic but increases complexity.  

Write-back requires tracking *dirty bits* for Modified lines. Upon eviction, the cache line is flushed to memory.  

---

### **4.2.5 Performance Analysis**  
Silicon-level MESI incurs overheads:  
- **Bus Contention**: Snooping networks scale poorly with core count.  
- **Directory Latency**: State updates introduce delays.  

Optimizations include:  
- **Prefetching**: Anticipating future reads to reduce misses.  
- **Cache Aliasing**: Using large caches to minimize conflicts.  

---

### **4.2.6 Comparison with Other Protocols**  
- **MOESI**: Adds an *Owned* state for write buffers, improving write performance.  
- **MESIF**: Adds a *Forwarding* state for faster reads.  

MESI remains popular due to its simplicity and compatibility with snooping architectures.  

---

### **4.2.7 Real-World Implications**  
At silicon level, MESI implementation affects:  
- **Power Consumption**: Invalidations increase bus activity, raising power.  
- **Scalability**: Limited to ~32 cores due to snooping overhead.  

Emerging systems use hybrid protocols (e.g., directory-based for large-scale systems) or coherence by software (e.g., transactional memory).  

---

### **4.2.8 Conclusion**  
MESI is a foundational protocol for cache coherence, balancing correctness and performance. Its silicon-level implementation involves intricate state machines, snooping networks, and write policies. Understanding MESI is critical for designing concurrent systems, from low-level cache controllers to high-level multithreaded applications.  

---

**End of Section 4.2**

---
## 4.3 Atomic Logic

**4.3 Atomic Logic**  
Concurrency in modern systems hinges on atomic logic, the fundamental building block for ensuring correctness in shared-memory parallelism. At its core, atomicity guarantees that certain operations appear indivisible, even when executed concurrently by multiple threads or cores. This section delves into the silicon-level implementation of atomic operations, their mathematical underpinnings, and their formalization in C++23.

---

### **4.3.1 The Essence of Atomicity**  
Atomic operations are indivisible units of execution. In hardware, this is achieved through **transactional memory** or **lock-free** mechanisms. Formally, an atomic operation \( \text{Op} \) satisfies:  
\[
\forall \text{thread } T_1, T_2: \text{ If } T_1 \text{ executes } \text{Op} \text{ and } T_2 \text{ executes } \text{Op}, \text{ then } T_1 \text{ and } T_2 \text{ observe a consistent state.}
\]  
This is enforced via **memory barriers** and **bus locks**, which serialize access to memory locations. At the silicon level, atomicity is implemented using:  
1. **Bus mastering**: Ensuring only one core accesses a memory location at a time.  
2. **Cache coherency protocols** (e.g., MESI): Maintaining consistency across caches.  
3. **Hardware transactions**: Intel's TSX or ARM's HLE use speculative execution to validate atomicity.

---

### **4.3.2 Hardware-Supported Atomic Operations**  
Atomic operations are classified by their **memory model** and **operation type**. Key operations include:  

#### **1. Load-Linked/Store-Conditional (LL/SC)**  
This two-phase protocol ensures exclusive access:  
1. **Load-Linked (LL)**: Reads a memory location and marks it as "busy."  
2. **Store-Conditional (SC)**: Atomically writes data if the location is unmarked.  
Silicon implementation involves:  
- **Tag bits** in caches to track LL operations.  
- **Bus snooping**: Detecting conflicting LL operations from other cores.  

#### **2. Compare-and-Swap (CAS)**  
A widely used atomic RMW (Read-Modify-Write) operation:  
\[
\text{CAS}(A, \text{expected}, \text{new}) \rightarrow \text{bool}
\]  
If the current value of \( A \) equals \( \text{expected} \), it updates \( A \) to \( \text{new} \) and returns \( \text{true} \). Otherwise, it returns \( \text{false} \).  
**Silicon depth**: CAS relies on:  
- **Forwarding** of the current value to the requesting core.  
- **Conditional write**: Only writes if the value matches.  

#### **3. Fetch-and-Add (FAA)**  
A common operation for counters:  
\[
\text{FAA}(A, \delta) \rightarrow \text{old value of } A
\]  
This adds \( \delta \) to \( A \) atomically.  
**Implementation**:  
- **Arithmetic units** in the memory controller handle the addition.  
- **Result forwarding** ensures the old value is returned without race.  

---

### **4.3.3 Memory Models and Sequential Consistency**  
Atomic operations alone do not guarantee correctness; they must be paired with a **memory model**. The C++23 standard formalizes memory models via the `memory_order` flags.  

#### **Formal Semantics**  
The memory model defines the ordering of memory operations across threads. Key flags include:  
- `memory_order_relaxed`: No synchronization, only atomicity.  
- `memory_order_consume`: Synchronizes with dependent operations.  
- `memory_order_acq_rel`: Acquires and releases for RMW operations.  

#### **Silicon Enforcement**  
Memory models are enforced via **cache invalidation** and **barrier instructions**:  
- **Acquire barriers**: Prevent reordering of reads after the barrier.  
- **Release barriers**: Prevent reordering of writes before the barrier.  

---

### **4.3.4 C++23 Atomic Library**  
C++23 enhances atomic operations with **strongly-typed** and **composable** interfaces. Key features:  

#### **1. `std::atomic` Specializations**  
```cpp
#include <atomic>
using namespace std::atomic_literals;

// Atomic flag for lock-free spinlocks
struct atomic_flag {
    bool test_expediting() volatile { ... }
    bool test_expediting() const volatile { ... }
    void clear() volatile { ... }
    void clear() const volatile { ... }
    void flag_test_and_set() volatile { ... }
    // ... (C++23 additions)
};
```

#### **2. `std::atomic_ref`**  
A generic wrapper for atomic access:  
```cpp
int x = 0;
auto ar = std::atomic_ref{x};
ar.fetch_add(1, memory_order_acq_rel);
```

#### **3. `std::atomic` for User-Defined Types**  
C++23 allows atomic operations on custom types via `std::atomic<T>` if `T` is trivially copyable.  

---

### **4.3.5 Example: Concurrent Counter**  
```cpp
#include <atomic>
#include <thread>

std::atomic_uint counter{0};

void increment() {
    for (int i = 0; i < 1000000; ++i) {
        counter.fetch_add(1, std::memory_order_acq_rel);
    }
}

int main() {
    std::thread t1(increment), t2(increment);
    t1.join(); t2.join();
    return counter.load(); // Expected 2000000
}
```

---

### **4.3.6 Formal Verification of Atomic Logic**  
Atomic operations can be modeled using **temporal logic**. For example, the correctness of a CAS loop can be expressed as:  
\[
\Box (\text{CAS}(A, \text{expected}, \text{new}) \implies \text{atomicity})
\]  
Tools like **TLA+** or **Coq** can formally verify atomic implementations.  

---

### **4.3.7 Performance Considerations**  
- **Bus contention**: LL/SC operations serialize access, leading to \( O(n) \) slowdowns.  
- **False sharing**: Modifying adjacent cache lines invalidates neighboring cores.  
- **Hardware transaction aborts**: CAS loops may retry excessively.  

---

### **4.3.8 Conclusion**  
Atomic logic is the bedrock of concurrent programming. From silicon-level transactions to C++23's standardized atomic library, modern systems provide robust mechanisms for ensuring atomicity. However, correctness requires careful pairing with memory models and formal verification. As Moore's Law slows, the silicon-level cost of atomic operations grows, demanding innovative approaches like **growable transactions** or **predictive consistency**.

---
## 4.4 SIMD AVX-512

**4.4 SIMD AVX-512**  
**Concurrency**  

---

### **4.4.1 Introduction**  
AVX-512 (Advanced Vector Extensions, Version 512) represents a paradigm shift in low-level parallelism, extending the concept of Single Instruction, Multiple Data (SIMD) to 512-bit registers. Unlike traditional SIMD (e.g., SSE/AVX2) which targets 256-bit or 128-bit lanes, AVX-512 enables **eight-way vectorization** (8×64-bit lanes), fundamentally altering memory throughput and computational density. In concurrent systems, AVX-512 leverages silicon-level parallelism to accelerate data-parallel workloads, such as matrix operations, cryptographic hashing, and digital signal processing. However, its adoption introduces unique challenges related to memory consistency, false sharing, and hardware resource conflicts.  

---

### **4.4.2 Hardware Background**  
Modern silicon architectures (Intel’s Haswell+ and AMD’s Zen 3+) integrate **AVX-512 decoders** into the core pipeline. These decoders split 512-bit instructions into **eight 64-bit micro-operations (µops)**, distributing execution across multiple functional units (FUs). Key hardware features include:  

- **Fused Multiply-Add (FMA)**: AVX-512 supports 512-bit FMA (e.g., `VFMADD512PD`), enabling fused operations for reduced latency and improved precision in floating-point calculations.  
- **Masking Logic**: Conditional execution via 512-bit masks (`K`-registers) allows dynamic vectorization without branch penalties.  
- **Conflict Detection**: Hardware monitors register dependencies (e.g., FMA result dependency) to prevent data hazards, but this incurs **latency penalties** (typically 5–10 cycles).  

Silicon-level analysis reveals that AVX-512 instructions consume **~10× more execution ports** than AVX-256, necessitating careful resource allocation. For instance, the Intel Ice Lake core includes 16 execution ports, with AVX-512 instructions often requiring 2–4 ports simultaneously.  

---

### **4.4.3 AVX-512 vs. Traditional SIMD**  
| **Metric**          | **AVX-256 (256-bit)** | **AVX-512 (512-bit)** |  
|----------------------|-----------------------|-----------------------|  
| **Lanes**            | 4×64-bit             | 8×64-bit             |  
| **Memory Bandwidth** | 64 B/cycle           | 128 B/cycle          |  
| **Latency**          | 5–10 cycles          | 8–15 cycles          |  
| **Throughput**       | 1–2 ops/cycle        | 0.5–1 op/cycle       |  

The **memory subsystem** must align with AVX-512’s throughput demands. For example, a 512-bit load (`VLOAD512`) requires **eight 64-bit memory accesses**, each with its own cache-line fetch. This amplifies **false sharing** risks: if two threads write to adjacent 64-byte cache lines, the hardware may serialize execution due to cache coherence protocols.  

---

### **4.4.4 Concurrency Challenges**  
#### **1. Memory Ordering**  
AVX-512 mandates explicit memory ordering via `memory_order` flags (C++11+). For instance:  
```cpp
atomic<uint64_t, memory_order_relaxed> buffer[8];
void producer() {
    for (int i = 0; i < 1000; ++i) {
        buffer[i % 8] = i; // AVX-512 vectorized write
    }
}
```  
Without `memory_order_relaxed`, compiler optimizations might reorder writes, violating AVX-512’s dependency tracking. The **sequentially consistent model** (`memory_order_seq_cst`) ensures correctness but incurs **~30% performance overhead** due to compiler-inserted fences.  

#### **2. False Sharing**  
Consider a 512-bit vector accessing 64-byte cache lines:  
```cpp
alignas(64) uint64_t data[256]; // 16KB, 16 cache lines
```
If two threads write to adjacent elements (e.g., `data[0]` and `data[1]`), the cache line containing `data[0..7]` and `data[8..15]` will be invalidated, forcing **cache-line bouncing**. This serializes AVX-512 operations, as the processor cannot execute out-of-order writes to the same cache line.  

#### **3. Hardware Resource Conflicts**  
AVX-512 instructions compete for execution ports, ALUs, and FPU units. For example:  
```cpp
__m512 a = _mm512_loadu_ps(data); // 4 ALU ops + 1 load  
__m512 b = _mm512_mul_ps(a, scalar); // 8 ALU ops  
```  
The `mul` operation may stall if the ALU units are occupied by prior instructions, reducing throughput by **~20%** in multithreaded scenarios.  

---

### **4.4.5 C++23 Integration**  
C++23 introduces features that synergize with AVX-512:  

- **`std::hardware_destructive_interference_size`**: Ensures proper alignment for AVX-512 vectors (e.g., `alignas(64)`).  
- **`std::atomic_ref`**: Simplifies vectorized atomic operations:  
  ```cpp  
  std::atomic_ref<__m512> vec{buffer};  
  vec = _mm512_loadu_ps(data); // atomic RMW with memory ordering  
  ```  
- **Coarray Fortran Support**: While niche, C++23’s concurrency model could enable **distributed AVX-512 kernels** across NUMA nodes.  

---

### **4.4.6 Performance Analysis**  
#### **Case Study: Matrix Multiplication**  
A 512-bit AVX-512 matrix multiplication (`matmul512`) achieves **~4× peak throughput** on a 32-core Intel Xeon, but:  
- **False sharing** reduces actual speedup to **2.5×** for matrices with stride-1 accesses.  
- **Memory-bound** workloads (e.g., sparse matrices) show no improvement due to serialized cache-line fetches.  

#### **Optimization Strategies**  
1. **Data Layout**: Pad matrices to 64-byte boundaries to minimize false sharing.  
2. **Loop Unrolling**: Unroll AVX-512 loops to 8× to amortize dependency checks.  
3. **Prefetching**: Use `_mm512_prefetch` to fetch cache lines before they are accessed.  

---

### **4.4.7 Future Directions**  
- **Heterogeneous Execution**: AVX-10 (Intel’s next-gen) will integrate ML accelerators with AVX-512, enabling **mixed-precision computations**.  
- **Formal Verification**: Tools like Verilog/SystemC for AVX-512 hardware simulation to detect race conditions at silicon level.  

---

### **Conclusion**  
AVX-512 represents a **double-edged sword** in concurrent systems. While it unlocks unprecedented computational density, its silicon-level complexity necessitates:  
- **Rigorous memory consistency checks**  
- **Cache-conscious data layouts**  
- **Compiler-assisted optimization**  

C++23’s concurrency primitives provide a foundation, but deeper hardware-software integration (e.g., Rust’s `atomic_cell`) may be required to fully exploit AVX-512’s potential.

---

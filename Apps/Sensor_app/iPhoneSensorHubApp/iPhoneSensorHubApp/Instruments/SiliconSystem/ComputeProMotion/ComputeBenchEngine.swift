import Foundation
import Combine
import Metal
import Accelerate
import CoreML
import QuartzCore

private struct ComputeBenchResult: Sendable {
    let gpuName: String
    let gpuGflops: Double
    let metalLatencyMs: Double
    let matrixGflops: Double
    let computeDevicesSummary: String
}

@MainActor
final class ComputeBenchManager: ObservableObject {
    weak var sharedContext: SharedSensorContext?
    @Published var isRunning: Bool = false
    @Published var gpuDeviceName: String = "--"
    @Published var gpuGFLOPS: Double = 0
    @Published var matrixGFLOPS: Double = 0
    @Published var metalLatencyMs: Double = 0
    @Published var computeDevicesSummary: String = "--"
    @Published var statusText: String = "Tap Run Benchmark to profile GPU & Accelerate"

    private var benchTask: Task<Void, Never>? = nil

    func cancel() {
        benchTask?.cancel()
        benchTask = nil
        isRunning = false
        sharedContext?.releaseResources(ownerID: "instrument.computeProMotion")
    }

    func runBenchmark() {
        guard !isRunning else { return }
        isRunning = true
        sharedContext?.acquireResources([.heavyCompute], ownerID: "instrument.computeProMotion", label: "GPU/vDSP Bench") { [weak self] in
            self?.cancel()
        }
        statusText = "Compiling Metal kernel & warming up CPU/GPU..."

        benchTask = Task.detached(priority: .userInitiated) { [weak self] in
            let result = Self.executeBenchmark()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.benchTask = nil
                self.isRunning = false
                guard let result else {
                    self.statusText = "Benchmark cancelled"
                    return
                }
                self.gpuDeviceName = result.gpuName
                self.gpuGFLOPS = result.gpuGflops
                self.metalLatencyMs = result.metalLatencyMs
                self.matrixGFLOPS = result.matrixGflops
                self.computeDevicesSummary = result.computeDevicesSummary
                self.statusText = result.gpuGflops > 0
                    ? String(format: "%@ | GPU %.0f GF | vDSP %.0f GF", result.gpuName, result.gpuGflops, result.matrixGflops)
                    : String(format: "Metal unavailable | vDSP %.0f GF", result.matrixGflops)
            }
        }
    }

    nonisolated private static func executeBenchmark() -> ComputeBenchResult? {
        // CoreML device enumeration (honest: reports available accelerators without claiming fake ANE GFLOPS)
        let devs = MLModel.availableComputeDevices
        let names = devs.map { d -> String in
            switch d {
            case .cpu: return "CPU"
            case .gpu: return "GPU"
            case .neuralEngine: return "Neural Engine"
            @unknown default: return "Other"
            }
        }
        let devSummary = names.isEmpty ? "Unknown" : names.joined(separator: " + ")

        var gpuName = "Unavailable"
        var gpuGflops = 0.0
        var gpuMs = 0.0

        if let mtl = MTLCreateSystemDefaultDevice(), let queue = mtl.makeCommandQueue() {
            gpuName = mtl.name
            let shader = """
            #include <metal_stdlib>
            using namespace metal;
            kernel void fma_bench(device float *out [[buffer(0)]], uint id [[thread_position_in_grid]]) {
                float x = float(id) * 0.0001f + 1.0f;
                float y = 1.00001f;
                for (int i = 0; i < 512; ++i) { x = fma(x, y, 0.0001f); y = fma(y, 0.99999f, 0.0002f); }
                out[id] = x + y;
            }
            """
            let threadCount = 1_048_576
            if let lib = try? mtl.makeLibrary(source: shader, options: nil),
               let fn = lib.makeFunction(name: "fma_bench"),
               let pipe = try? mtl.makeComputePipelineState(function: fn),
               let buf = mtl.makeBuffer(length: threadCount * MemoryLayout<Float>.size, options: .storageModeShared) {
                let tgSize = Swift.min(pipe.maxTotalThreadsPerThreadgroup, 256)
                let tg = MTLSize(width: tgSize, height: 1, depth: 1)
                let grid = MTLSize(width: threadCount, height: 1, depth: 1)

                // Warmup pass
                if let warm = queue.makeCommandBuffer(), let enc = warm.makeComputeCommandEncoder() {
                    enc.setComputePipelineState(pipe)
                    enc.setBuffer(buf, offset: 0, index: 0)
                    enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
                    enc.endEncoding()
                    warm.commit()
                    warm.waitUntilCompleted()
                }
                if Task.isCancelled { return nil }

                // Timed GPU pass using hardware gpuStartTime / gpuEndTime when available
                if let cmd = queue.makeCommandBuffer(), let enc = cmd.makeComputeCommandEncoder() {
                    enc.setComputePipelineState(pipe)
                    enc.setBuffer(buf, offset: 0, index: 0)
                    enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
                    enc.endEncoding()
                    let hostT0 = CACurrentMediaTime()
                    cmd.commit()
                    cmd.waitUntilCompleted()
                    let hostDt = CACurrentMediaTime() - hostT0
                    if cmd.status == .completed {
                        let gpuDt = cmd.gpuEndTime > cmd.gpuStartTime ? (cmd.gpuEndTime - cmd.gpuStartTime) : hostDt
                        gpuMs = gpuDt * 1000.0
                        // 2 FMAs/iter * 2 FLOPs/FMA * 512 iters = 2048 FLOPs/thread
                        let totalFlops = Double(threadCount) * 2048.0
                        gpuGflops = (totalFlops / Swift.max(gpuDt, 1e-6)) / 1e9
                    }
                }
            }
        }

        if Task.isCancelled { return nil }

        // Accelerate vDSP_mmul 512x512 FP32 with warmup + 3 timed runs
        let m = 512
        let a = [Float](repeating: 1.001, count: m * m)
        let b = [Float](repeating: 0.999, count: m * m)
        var c = [Float](repeating: 0, count: m * m)
        vDSP_mmul(a, 1, b, 1, &c, 1, vDSP_Length(m), vDSP_Length(m), vDSP_Length(m))
        let t0 = CACurrentMediaTime()
        for _ in 0..<3 {
            vDSP_mmul(a, 1, b, 1, &c, 1, vDSP_Length(m), vDSP_Length(m), vDSP_Length(m))
        }
        let matDt = (CACurrentMediaTime() - t0) / 3.0
        let matGflops = (2.0 * Double(m) * Double(m) * Double(m) / Swift.max(matDt, 1e-6)) / 1e9

        return ComputeBenchResult(
            gpuName: gpuName,
            gpuGflops: gpuGflops,
            metalLatencyMs: gpuMs,
            matrixGflops: matGflops,
            computeDevicesSummary: devSummary
        )
    }
}

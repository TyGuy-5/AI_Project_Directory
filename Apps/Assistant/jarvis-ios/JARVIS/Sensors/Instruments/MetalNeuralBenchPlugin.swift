import SwiftUI
import Combine
import Foundation
import Metal
import Accelerate
import CoreML
import QuartzCore

@MainActor
final class MetalNeuralBenchPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.metalNeuralBench"
    let title = "Metal GPU & Accelerate / Neural Bench"
    let subtitle = "Runtime Metal FMA compute GFLOPS, GPU frame-time & matrix latency"
    let icon = "memorychip"
    let accent = LabTheme.teal
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Benchmarks Apple Silicon compute subsystems directly on device: compiles and dispatches a custom Metal Shading Language (MSL) FMA vector kernel to measure GPU GFLOPS and dispatch frame-time, alongside an Accelerate vDSP/AMX matrix-multiply latency test and CoreML compute-unit probe."
    let hardwareSource = "Metal MTLDevice Runtime Shader | Accelerate vDSP_mmul | CoreML MLComputeDevice"
    let usageTips = "Tap Run Benchmark to measure peak GPU compute throughput and matrix latency. Run again while warm to observe thermal throttling effects."

    @Published var gpuName: String = "--"
    @Published var isRunning: Bool = false
    @Published var gpuFrameMs: Double? = nil
    @Published var gpuGFLOPS: Double? = nil
    @Published var matrixLatencyMs: Double? = nil
    @Published var matrixGFLOPS: Double? = nil
    @Published var neuralDeviceCount: Int = 0
    @Published var statusText: String = "Silicon Bench Standby"

    init() {
        if let dev = MTLCreateSystemDefaultDevice() {
            gpuName = dev.name
        } else {
            gpuName = "Metal Unavailable (Simulator)"
        }
        neuralDeviceCount = MLModel.availableComputeDevices.count
    }

    func runBenchmark() {
        guard !isRunning else { return }
        isRunning = true
        statusText = "Running GPU & Matrix benchmarks..."

        Task.detached(priority: .userInitiated) {
            let gpuRes = Self.runMetalFMA()
            let matRes = Self.runAccelerateMatMul()
            await MainActor.run {
                self.gpuFrameMs = gpuRes.ms
                self.gpuGFLOPS = gpuRes.gflops
                self.matrixLatencyMs = matRes.ms
                self.matrixGFLOPS = matRes.gflops
                self.isRunning = false
                if let g = gpuRes.gflops {
                    self.statusText = String(format: "GPU %.1f GFLOPS | Matrix %.1f GFLOPS", g, matRes.gflops)
                } else {
                    self.statusText = String(format: "Matrix %.1f GFLOPS (GPU unavailable)", matRes.gflops)
                }
            }
        }
    }

    nonisolated private static func runMetalFMA() -> (ms: Double?, gflops: Double?) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            return (nil, nil)
        }
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        kernel void fma_bench(device float *buf [[buffer(0)]], uint id [[thread_position_in_grid]]) {
            float x = buf[id];
            float y = 1.0001f;
            for (int i = 0; i < 256; i++) {
                x = fma(x, y, 0.0001f);
            }
            buf[id] = x;
        }
        """
        guard let lib = try? device.makeLibrary(source: source, options: nil),
              let fn = lib.makeFunction(name: "fma_bench"),
              let pso = try? device.makeComputePipelineState(function: fn) else {
            return (nil, nil)
        }

        let count = 1_048_576
        guard let buffer = device.makeBuffer(length: count * MemoryLayout<Float>.stride, options: .storageModeShared) else {
            return (nil, nil)
        }

        let start = CACurrentMediaTime()
        guard let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeComputeCommandEncoder() else {
            return (nil, nil)
        }
        enc.setComputePipelineState(pso)
        enc.setBuffer(buffer, offset: 0, index: 0)
        let tg = MTLSize(width: min(256, pso.maxTotalThreadsPerThreadgroup), height: 1, depth: 1)
        let grid = MTLSize(width: count, height: 1, depth: 1)
        enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
        enc.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        let elapsed = max(1e-6, CACurrentMediaTime() - start)
        let totalOps = Double(count) * 256.0 * 2.0 // FMA = 2 FLOPs
        return (elapsed * 1000.0, (totalOps / elapsed) / 1e9)
    }

    nonisolated private static func runAccelerateMatMul() -> (ms: Double, gflops: Double) {
        let n = 512
        var a = [Float](repeating: 1.001, count: n * n)
        var b = [Float](repeating: 0.999, count: n * n)
        var c = [Float](repeating: 0, count: n * n)
        let start = CACurrentMediaTime()
        vDSP_mmul(&a, 1, &b, 1, &c, 1, vDSP_Length(n), vDSP_Length(n), vDSP_Length(n))
        let elapsed = max(1e-6, CACurrentMediaTime() - start)
        let ops = 2.0 * Double(n) * Double(n) * Double(n)
        return (elapsed * 1000.0, (ops / elapsed) / 1e9)
    }

    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(MetalNeuralBenchView(plugin: self, compact: compact))
    }
}

private struct MetalNeuralBenchView: View {
    @ObservedObject var plugin: MetalNeuralBenchPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.gpuName)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isRunning ? "Running..." : "Run Bench") { plugin.runBenchmark() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(LabTheme.teal.opacity(0.14))
                    .foregroundStyle(LabTheme.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(plugin.isRunning)
            }

            HStack(spacing: 10) {
                MetricCell(label: "GPU GFLOPS", value: plugin.gpuGFLOPS.map { String(format: "%.1f", $0) } ?? "--")
                MetricCell(label: "GPU TIME", value: plugin.gpuFrameMs.map { String(format: "%.2f ms", $0) } ?? "--")
                MetricCell(label: "MATMUL", value: plugin.matrixLatencyMs.map { String(format: "%.2f ms", $0) } ?? "--")
            }

            if !compact {
                HStack(spacing: 10) {
                    MetricCell(label: "MATMUL GFLOPS", value: plugin.matrixGFLOPS.map { String(format: "%.1f", $0) } ?? "--")
                    MetricCell(label: "COREML DEVICES", value: "\(plugin.neuralDeviceCount)")
                }
            }
        }
    }
}

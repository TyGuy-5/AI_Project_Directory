import Foundation
import SwiftUI

@MainActor
final class ComputeProMotionInstrument: InstrumentPlugin {
    let compute: ComputeProMotionEngine
    let computeBench: ComputeBenchManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.computeProMotion",
        title: "CPU, GPU Bench & ProMotion",
        subtitle: "Per-core CPU, Metal/vDSP bench, OLED Hz & RAM",
        symbol: "cpu",
        accentHex: 0x0A7D85,
        category: .siliconSystem,
        tags: [.silicon, .system, .hardware, .passive],
        resources: [.heavyCompute],
        permissions: [],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Darwin kernel telemetry for per-core CPU load, live BSD network throughput, adaptive ProMotion OLED refresh rate, RAM/storage/uptime, plus on-demand Metal GPU / Accelerate vDSP / CoreML benchmarks.",
        hardwareSource: "Darwin host_processor_info | CADisplayLink | Metal | Accelerate | CoreML",
        usageTips: "Benchmarks acquire a .heavyCompute lease so thermal/power spikes are flagged in the active strip."
    )

    init(compute: ComputeProMotionEngine, computeBench: ComputeBenchManager) {
        self.compute = compute
        self.computeBench = computeBench
    }

    var isRunning: Bool { compute.isActive || computeBench.isRunning }
    func pause() { computeBench.cancel(); compute.stop() }
    func resume() { compute.start() }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        computeBench.sharedContext = context
        return AnyView(ComputeProMotionView(compute: compute, computeBench: computeBench, compact: compact))
    }
}

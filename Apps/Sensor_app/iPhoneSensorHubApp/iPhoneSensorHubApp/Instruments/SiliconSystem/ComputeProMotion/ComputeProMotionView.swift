import SwiftUI

enum ComputeLabTab: String, CaseIterable, Identifiable {
    case live = "Live Telemetry"
    case bench = "GPU & vDSP"
    var id: String { rawValue }
}

struct ComputeProMotionView: View {
    @ObservedObject var compute: ComputeProMotionEngine
    @ObservedObject var computeBench: ComputeBenchManager
    let compact: Bool
    @State private var computeTab: ComputeLabTab = .live

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MetricCell(label: "TOTAL CPU", value: String(format: "%.0f%%", compute.totalCPUPct))
                MetricCell(label: "DOWN / UP", value: "\(LabFormatters.formatThroughput(compute.netDownKBps)) / \(LabFormatters.formatThroughput(compute.netUpKBps))")
                MetricCell(label: "PROMOTION", value: "\(compute.liveRefreshHz)/\(compute.maxRefreshHz) Hz")
            }

            if !compact {
                LabSegmentBar(items: ComputeLabTab.allCases, selection: $computeTab, title: \.rawValue, accent: LabTheme.teal)

                if computeTab == .live {
                    perCoreCPUBars
                    SparklineChartView(values: compute.netDownHistory, color: LabTheme.teal, title: "NETWORK DOWNLOAD (KB/s)", unit: "KB/s")
                    HStack(spacing: 8) {
                        MetricCell(label: "RAM USED", value: String(format: "%.1f / %.1f GB", compute.ramUsedGB, compute.ramTotalGB))
                        MetricCell(label: "FREE STORAGE", value: String(format: "%.1f GB", compute.freeStorageGB))
                        MetricCell(label: "UPTIME / BRI", value: "\(compute.systemUptimeText) · \(compute.brightnessPct)%")
                    }
                } else {
                    HStack {
                        Text(computeBench.statusText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                            .lineLimit(2)
                        Spacer()
                        Button(computeBench.isRunning ? "Cancel" : "Run Bench") {
                            if computeBench.isRunning { computeBench.cancel() } else { computeBench.runBenchmark() }
                        }
                        .buttonStyle(LabActionButtonStyle(color: computeBench.isRunning ? LabTheme.crimson : LabTheme.teal, isActive: computeBench.isRunning, filledWhenInactive: true))
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "METAL GPU", value: computeBench.gpuGFLOPS > 0 ? String(format: "%.0f GF", computeBench.gpuGFLOPS) : "--")
                        MetricCell(label: "vDSP 512³", value: computeBench.matrixGFLOPS > 0 ? String(format: "%.0f GF", computeBench.matrixGFLOPS) : "--")
                        MetricCell(label: "GPU TIME", value: computeBench.metalLatencyMs > 0 ? String(format: "%.2f ms", computeBench.metalLatencyMs) : "--")
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "GPU DEVICE", value: computeBench.gpuDeviceName)
                        MetricCell(label: "COREML DEVS", value: computeBench.computeDevicesSummary)
                    }
                }
            }
        }
    }

    private var perCoreCPUBars: some View {
    VStack(alignment: .leading, spacing: 6) {
        Text("PER-CORE CPU (\(compute.perCoreCPU.count) CORES)")
            .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        HStack(spacing: 6) {
            ForEach(0..<compute.perCoreCPU.count, id: \.self) { idx in
                let pct = compute.perCoreCPU[idx]
                VStack(spacing: 4) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4).fill(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 4).stroke(LabTheme.hairline, lineWidth: 1)).frame(height: 44)
                        RoundedRectangle(cornerRadius: 4).fill(pct > 75 ? LabTheme.crimson : LabTheme.teal).frame(height: Swift.max(4, CGFloat(pct / 100.0) * 44))
                    }
                    Text("C\(idx)").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
}

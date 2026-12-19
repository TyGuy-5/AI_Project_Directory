import Foundation
import Combine
import UIKit
import QuartzCore
import Darwin

private final class DisplayLinkProxy: NSObject {
    weak var owner: ComputeProMotionEngine?
    init(owner: ComputeProMotionEngine) { self.owner = owner }
    @objc func tick(_ link: CADisplayLink) {
        MainActor.assumeIsolated {
            owner?.onDisplayFrame(link)
        }
    }
}

/// Per-core Darwin CPU load, BSD network throughput, adaptive ProMotion Hz, RAM, storage, and uptime.
@MainActor
final class ComputeProMotionEngine: NSObject, ObservableObject {
    @Published var perCoreCPU: [Double] = []
    @Published var totalCPUPct: Double = 0.0
    @Published var liveRefreshHz: Int = 60
    @Published var maxRefreshHz: Int = 60
    @Published var brightnessPct: Int = 50
    @Published var ramUsedGB: Double = 0
    @Published var ramTotalGB: Double = 0
    @Published var freeStorageGB: Double = 0
    @Published var systemUptimeText: String = "--"
    @Published var netDownKBps: Double = 0
    @Published var netUpKBps: Double = 0
    @Published var netDownHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var isActive: Bool = false

    private var timer: Timer?
    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var smoothedHz: Double = 60.0
    private var prevCPUInfo: [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] = []
    private var prevNetInBytes: UInt64 = 0
    private var prevNetOutBytes: UInt64 = 0
    private var prevNetSampleTime: TimeInterval = 0

    override init() {
        super.init()
        maxRefreshHz = UIScreen.main.maximumFramesPerSecond
        ramTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        start()
    }

    deinit {
        timer?.invalidate()
        displayLink?.invalidate()
    }

    func start() {
        isActive = true
        startDisplayLink()
        pollSystemMetrics()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollSystemMetrics()
            }
        }
    }

    func stop() {
        isActive = false
        timer?.invalidate(); timer = nil
        displayLink?.invalidate(); displayLink = nil
    }

    private func startDisplayLink() {
        displayLink?.invalidate()
        let proxy = DisplayLinkProxy(owner: self)
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    fileprivate func onDisplayFrame(_ link: CADisplayLink) {
        if lastFrameTimestamp > 0 {
            let dt = link.timestamp - lastFrameTimestamp
            if dt > 0.002 && dt < 0.5 {
                let instHz = 1.0 / dt
                smoothedHz = (smoothedHz * 0.85) + (instHz * 0.15)
                liveRefreshHz = Swift.min(maxRefreshHz, Swift.max(10, Int(smoothedHz.rounded())))
            }
        }
        lastFrameTimestamp = link.timestamp
    }

    private func pollSystemMetrics() {
        brightnessPct = Int((UIScreen.main.brightness * 100.0).rounded())
        pollPerCoreCPU()
        pollMemoryUsage()
        pollStorage()
        pollNetworkThroughput()

        let up = Int(ProcessInfo.processInfo.systemUptime)
        let d = up / 86400
        let h = (up % 86400) / 3600
        let m = (up % 3600) / 60
        systemUptimeText = d > 0 ? "\(d)d \(h)h \(m)m" : "\(h)h \(m)m"
    }

    private func pollPerCoreCPU() {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return }
        defer {
            let size = vm_size_t(MemoryLayout<integer_t>.stride * Int(numCPUInfo))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let coreCount = Int(numCPUs)
        var current: [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] = []
        var loads: [Double] = []

        for i in 0..<coreCount {
            let base = Int(CPU_STATE_MAX) * i
            let u = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let s = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idl = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let n = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            current.append((u, s, idl, n))

            if i < prevCPUInfo.count {
                let du = Double(u &- prevCPUInfo[i].user)
                let ds = Double(s &- prevCPUInfo[i].sys)
                let di = Double(idl &- prevCPUInfo[i].idle)
                let dn = Double(n &- prevCPUInfo[i].nice)
                let total = du + ds + di + dn
                let used = du + ds + dn
                loads.append(total > 0 ? Swift.min(100.0, Swift.max(0.0, (used / total) * 100.0)) : 0.0)
            } else {
                loads.append(0.0)
            }
        }
        prevCPUInfo = current
        perCoreCPU = loads
        totalCPUPct = loads.isEmpty ? 0.0 : loads.reduce(0, +) / Double(loads.count)
    }

    private func pollMemoryUsage() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let pageSize = Double(vm_kernel_page_size)
            let active = Double(stats.active_count) * pageSize
            let wired = Double(stats.wire_count) * pageSize
            let compressed = Double(stats.compressor_page_count) * pageSize
            ramUsedGB = (active + wired + compressed) / 1_073_741_824.0
        }
    }

    private func pollStorage() {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let vals = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = vals.volumeAvailableCapacityForImportantUsage {
            freeStorageGB = Double(bytes) / 1_000_000_000.0
        }
    }

    private func pollNetworkThroughput() {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first

        while let cur = ptr {
            if let namePtr = cur.pointee.ifa_name,
               let addr = cur.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let dataPtr = cur.pointee.ifa_data {
                let name = String(cString: namePtr)
                if name.hasPrefix("en") || name.hasPrefix("pdp_ip") {
                    let netData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    totalIn &+= UInt64(netData.ifi_ibytes)
                    totalOut &+= UInt64(netData.ifi_obytes)
                }
            }
            ptr = cur.pointee.ifa_next
        }

        let now = CACurrentMediaTime()
        if prevNetSampleTime > 0 && now > prevNetSampleTime {
            let dt = now - prevNetSampleTime
            let dIn = totalIn >= prevNetInBytes ? Double(totalIn - prevNetInBytes) : 0
            let dOut = totalOut >= prevNetOutBytes ? Double(totalOut - prevNetOutBytes) : 0
            netDownKBps = (dIn / 1024.0) / dt
            netUpKBps = (dOut / 1024.0) / dt
            netDownHistory.append(netDownKBps)
            if netDownHistory.count > 60 { netDownHistory.removeFirst() }
        }
        prevNetInBytes = totalIn
        prevNetOutBytes = totalOut
        prevNetSampleTime = now
    }
}

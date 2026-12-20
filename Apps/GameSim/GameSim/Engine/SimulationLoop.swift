import Foundation

/// Tracks frame-to-frame delta time inside a `TimelineView(.animation)` pass without mutating `@State` every frame.
final class FrameDeltaClock {
    private var lastDate: Date?
    private(set) var elapsed: TimeInterval = 0

    func reset() {
        lastDate = nil
        elapsed = 0
    }

    /// Computes clamped delta time (capped at 1/20s to avoid physics spikes after backgrounding).
    func step(to date: Date) -> TimeInterval {
        guard let last = lastDate else {
            lastDate = date
            return 0
        }
        let rawDt = date.timeIntervalSince(last)
        lastDate = date
        let dt = min(max(0, rawDt), 0.05)
        elapsed += dt
        return dt
    }
}

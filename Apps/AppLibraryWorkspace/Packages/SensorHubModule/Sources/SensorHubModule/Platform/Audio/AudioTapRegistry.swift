import Foundation

/// Pure ref-counted tap subscriber registry so fan-out logic is unit-testable without audio hardware.
nonisolated final class AudioTapRegistry<Payload>: @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [String: @Sendable (Payload) -> Void] = [:]

    var ownerIDs: Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(handlers.keys)
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return handlers.count
    }

    /// Adds/replaces a handler and returns true if this transition moved count from 0 -> 1.
    @discardableResult
    func insert(ownerID: String, handler: @escaping @Sendable (Payload) -> Void) -> Bool {
        lock.lock()
        let wasEmpty = handlers.isEmpty
        handlers[ownerID] = handler
        lock.unlock()
        return wasEmpty
    }

    /// Removes a handler and returns true if this transition moved count from 1 -> 0.
    @discardableResult
    func remove(ownerID: String) -> Bool {
        lock.lock()
        let removed = handlers.removeValue(forKey: ownerID) != nil
        let isNowEmpty = removed && handlers.isEmpty
        lock.unlock()
        return isNowEmpty
    }

    func removeAll() {
        lock.lock()
        handlers.removeAll()
        lock.unlock()
    }

    func broadcast(_ payload: Payload) {
        lock.lock()
        let snapshot = Array(handlers.values)
        lock.unlock()
        for handler in snapshot {
            handler(payload)
        }
    }
}

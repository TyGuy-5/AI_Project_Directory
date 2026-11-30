import Foundation
import Combine

/// Central registry for all drop-in instrument plugins.
/// To add a new feature:
/// 1. Drop its .swift file into Instruments/.
/// 2. Append one instance to `plugins` below.
@MainActor
final class InstrumentRegistry: ObservableObject {
    let plugins: [any InstrumentPlugin] = [
        // Plugins are registered here as each domain is added.
    ]

    func plugin(for id: String) -> (any InstrumentPlugin)? {
        plugins.first(where: { $0.id == id })
    }

    func pauseAll() {
        plugins.forEach { $0.pause() }
    }

    func resumeAll() {
        plugins.forEach { $0.resume() }
    }
}

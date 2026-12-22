import Foundation

/// Centralized persistence keys and helpers for high scores, best times, wins, and chip balances.
enum ScoreStore {
    static let defaults = UserDefaults.standard

    static func integer(forKey key: String) -> Int {
        defaults.integer(forKey: key)
    }

    static func set(_ value: Int, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    /// Records a score if it beats the existing stored maximum. Returns the updated best score.
    @discardableResult
    static func recordHighScore(_ score: Int, forKey key: String) -> Int {
        let current = defaults.integer(forKey: key)
        if score > current {
            defaults.set(score, forKey: key)
            return score
        }
        return current
    }

    /// Records a score/time/moves count if it is lower than the existing non-zero best.
    @discardableResult
    static func recordBestLow(_ value: Int, forKey key: String) -> Int {
        guard value > 0 else { return defaults.integer(forKey: key) }
        let current = defaults.integer(forKey: key)
        if current == 0 || value < current {
            defaults.set(value, forKey: key)
            return value
        }
        return current
    }

    /// Increments a win counter by 1 and returns the updated total.
    @discardableResult
    static func incrementWins(forKey key: String) -> Int {
        let updated = defaults.integer(forKey: key) + 1
        defaults.set(updated, forKey: key)
        return updated
    }
}

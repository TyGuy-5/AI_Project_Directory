import Foundation

/// Pure ref-counted CoreLocation consumer tracker (unit-testable without GPS hardware).
struct LocationConsumerTracker: Sendable {
    private var locationOwners: Set<String> = []
    private var headingOwners: Set<String> = []

    var needsLocation: Bool { !locationOwners.isEmpty }
    var needsHeading: Bool { !headingOwners.isEmpty }
    var activeOwnerIDs: Set<String> { locationOwners.union(headingOwners) }
    var locationOwnerIDs: Set<String> { locationOwners }
    var headingOwnerIDs: Set<String> { headingOwners }

    mutating func request(ownerID: String, needsHeading: Bool) -> (shouldStartLocation: Bool, shouldStartHeading: Bool, shouldStopHeading: Bool) {
        let wasLocEmpty = locationOwners.isEmpty
        let wasHeadEmpty = headingOwners.isEmpty
        locationOwners.insert(ownerID)
        let hadHeading = headingOwners.contains(ownerID)
        if needsHeading {
            headingOwners.insert(ownerID)
        } else {
            headingOwners.remove(ownerID)
        }
        return (
            wasLocEmpty && !locationOwners.isEmpty,
            wasHeadEmpty && !headingOwners.isEmpty,
            hadHeading && headingOwners.isEmpty
        )
    }

    mutating func release(ownerID: String) -> (shouldStopLocation: Bool, shouldStopHeading: Bool) {
        let hadLoc = locationOwners.remove(ownerID) != nil
        let hadHead = headingOwners.remove(ownerID) != nil
        return (hadLoc && locationOwners.isEmpty, hadHead && headingOwners.isEmpty)
    }

    mutating func clearAll() {
        locationOwners.removeAll()
        headingOwners.removeAll()
    }
}

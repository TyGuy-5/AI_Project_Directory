import Foundation

/// Integer 2D coordinate usable for both (x, y) and (row, col) grid games.
struct GridPoint: Hashable, Equatable {
    var x: Int
    var y: Int

    init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    init(r: Int, c: Int) {
        self.x = c
        self.y = r
    }

    var r: Int { y }
    var c: Int { x }

    func manhattanDistance(to other: GridPoint) -> Int {
        abs(x - other.x) + abs(y - other.y)
    }

    func moved(by direction: GridDirection) -> GridPoint {
        let d = direction.delta
        return GridPoint(x: x + d.dx, y: y + d.dy)
    }
}

/// Cardinal movement directions on a 2D grid.
enum GridDirection: CaseIterable {
    case up, down, left, right

    var delta: (dx: Int, dy: Int) {
        switch self {
        case .up: (0, -1)
        case .down: (0, 1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }
    }

    func isOpposite(to other: GridDirection) -> Bool {
        switch (self, other) {
        case (.up, .down), (.down, .up), (.left, .right), (.right, .left):
            return true
        default:
            return false
        }
    }
}

/// Shared 2D grid indexing, neighbor lookup, and traversal helpers.
enum GridMath {
    static let orthogonalOffsets: [(dr: Int, dc: Int)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    static let allEightOffsets: [(dr: Int, dc: Int)] = [
        (-1, -1), (-1, 0), (-1, 1),
        (0, -1),           (0, 1),
        (1, -1),  (1, 0),  (1, 1)
    ]

    static func inBounds(r: Int, c: Int, rows: Int, cols: Int) -> Bool {
        r >= 0 && r < rows && c >= 0 && c < cols
    }

    static func index(r: Int, c: Int, cols: Int) -> Int {
        r * cols + c
    }

    static func coords(index: Int, cols: Int) -> (r: Int, c: Int) {
        (index / cols, index % cols)
    }

    static func orthogonalNeighbors(of point: GridPoint, rows: Int, cols: Int) -> [GridPoint] {
        orthogonalOffsets.compactMap { dr, dc in
            let nr = point.r + dr
            let nc = point.c + dc
            return inBounds(r: nr, c: nc, rows: rows, cols: cols) ? GridPoint(r: nr, c: nc) : nil
        }
    }

    static func eightWayNeighbors(ofIndex index: Int, rows: Int, cols: Int) -> [Int] {
        let (r, c) = coords(index: index, cols: cols)
        var result: [Int] = []
        result.reserveCapacity(8)
        for (dr, dc) in allEightOffsets {
            let nr = r + dr
            let nc = c + dc
            if inBounds(r: nr, c: nc, rows: rows, cols: cols) {
                result.append(nr * cols + nc)
            }
        }
        return result
    }
}

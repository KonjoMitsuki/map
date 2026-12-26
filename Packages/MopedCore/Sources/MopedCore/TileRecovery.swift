import Foundation

/// M03・M07: 再試行・背景切替の前のタイルが遅れて失敗しても、新しい表示を壊さない。
public struct TileRecovery: Sendable {
    public private(set) var generation = UUID()
    public private(set) var failed = false
    public init() {}
    public mutating func reset() { generation = UUID(); failed = false }
    public mutating func reportFailure(from generation: UUID) {
        guard self.generation == generation else { return }
        failed = true
    }
}

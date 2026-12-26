import Foundation

/// M02・M07: プレビューと確定した目的地を分離。外部検索結果を永続化しない。
public struct ApplePlace: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let name: String
    public let point: GeoPoint
    public init(name: String, point: GeoPoint) { self.name = name; self.point = point }
}

public struct ApplePlaceSelection: Sendable {
    public private(set) var preview: ApplePlace?
    public private(set) var destination: ApplePlace?
    public init() {}

    public mutating func show(_ place: ApplePlace?, on background: BackgroundMap) {
        guard background.canSearchApple else { clear(); return }
        preview = place
    }

    public mutating func confirm(on background: BackgroundMap) {
        guard background.canSearchApple else { clear(); return }
        guard let preview else { return }
        destination = preview
        self.preview = nil
    }

    public mutating func clear() { self = Self() }
}

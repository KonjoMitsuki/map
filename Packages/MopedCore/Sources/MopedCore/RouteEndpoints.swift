import Foundation

/// N01: Stops are an in-memory draft. Deliberately not Codable: coordinates selected
/// from an external map never enter the journal, backup or preferences.
public struct RouteEndpoints: Sendable {
    public struct Stop: Equatable, Sendable {
        public enum Source: Equatable, Sendable { case current, user, apple, mapCenter(BackgroundMap) }
        public let name: String
        public let point: GeoPoint
        public let source: Source
        public init?(name: String, point: GeoPoint, source: Source) {
            guard point.isValid, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self.name = name; self.point = point; self.source = source
        }
    }
    public enum State: Equatable, Sendable { case needsOrigin, needsDestination, sameLocation, noMopedProvider }
    public var origin: Stop?
    public var destination: Stop?
    public init() {}
    public var state: State {
        guard let origin else { return .needsOrigin }
        guard let destination else { return .needsDestination }
        guard origin.point != destination.point else { return .sameLocation }
        return .noMopedProvider
    }
    // A map switch invalidates Apple-derived coordinates. User-authored pins may stay.
    public mutating func changingBackground(to background: BackgroundMap) {
        func valid(_ stop: Stop?) -> Bool {
            switch stop?.source {
            case .apple: return background.canSearchApple
            case .mapCenter(let source): return source == background
            default: return true
            }
        }
        if !valid(origin) { origin = nil }
        if !valid(destination) { destination = nil }
    }
    public static func current(_ fix: Fix?, at now: Date) -> Stop? {
        guard let fix, fix.isValid, fix.accuracy <= 50,
              (0...30).contains(now.timeIntervalSince(fix.time)) else { return nil }
        return Stop(name: "選択時の現在地", point: fix.point, source: .current)
    }
}

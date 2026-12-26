import Foundation

/// N07: provider compatibility must be supplied on route acceptance, not guessed.
public struct NavigationMapGate: Sendable {
    public enum State: Equatable, Sendable {
        case idle
        case guiding(allowed: Set<BackgroundMap>)
        case requiresNewRoute
    }
    public enum Resolution: Sendable { case stay, endGuidance, prepareNewRoute }
    public private(set) var state = State.idle
    public private(set) var pending: BackgroundMap?
    public init() {}
    public mutating func end() { state = .idle; pending=nil }
    /// Only for a future verified, compatible provider; no test route is activated in the app.
    @discardableResult public mutating func begin(on background: BackgroundMap, allowed: Set<BackgroundMap>) -> Bool {
        guard allowed.contains(background) else { return false }
        state = .guiding(allowed:allowed); pending=nil; return true
    }
    /// nil means keep the current background until the user decides.
    public mutating func request(_ target: BackgroundMap) -> BackgroundMap? {
        if case let .guiding(allowed) = state, !allowed.contains(target) {
            pending=target; return nil
        }
        pending=nil; return target
    }
    public mutating func resolve(_ action: Resolution) -> BackgroundMap? {
        guard let target=pending else { return nil }
        pending=nil
        switch action {
        case .stay: return nil
        case .endGuidance: state = .idle
        case .prepareNewRoute: state = .requiresNewRoute
        }
        return target
    }
}

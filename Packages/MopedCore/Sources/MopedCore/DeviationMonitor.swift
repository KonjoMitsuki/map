import Foundation

/// N04: owner of an in-memory route only. It never sends fixes to a network
/// provider and has no reference to the recorder. Thresholds must be calibrated
/// on a real device; deliberately no production defaults.
public struct DeviationMonitor: Sendable {
    public struct Policy: Sendable {
        let meters, maxAccuracy, maxGap, maxAge: Double
        let consecutive: Int
        public init?(meters: Double, maxAccuracy: Double, consecutive: Int, maxGap: Double, maxAge: Double) {
            guard [meters,maxAccuracy,maxGap,maxAge].allSatisfy({$0.isFinite && $0>0}), consecutive>=2 else { return nil }
            self.meters=meters;self.maxAccuracy=maxAccuracy;self.consecutive=consecutive;self.maxGap=maxGap;self.maxAge=maxAge
        }
    }
    public enum State: Equatable, Sendable { case guiding, requesting(UUID), unavailable }
    public private(set) var state = State.guiding
    private var shape: [GeoPoint], lastTime: Date?, consecutive = 0
    private let policy: Policy
    public init?(shape: [GeoPoint], policy: Policy) {
        guard Self.valid(shape) else { return nil }
        self.shape=shape;self.policy=policy
    }
    private static func valid(_ shape: [GeoPoint]) -> Bool {
        guard shape.count>=2, shape.allSatisfy({$0.isValid && abs($0.latitude)<80}) else { return false }
        // Local metric approximation only for short segments; malformed/unsuited shapes are rejected.
        let lengths = zip(shape,shape.dropFirst()).map { $0.meters(to:$1) }
        return lengths.contains(where:{$0>0}) && lengths.allSatisfy({$0<=10_000})
    }
    private func distance(_ p: GeoPoint) -> Double {
        let k = 6_371_008.8 * Double.pi / 180, kx=k*cos(p.latitude * .pi/180)
        func wrap(_ delta: Double)->Double { delta - 360*((delta+180)/360).rounded(.down) }
        var best = Double.infinity
        for (a,b) in zip(shape,shape.dropFirst()) {
            let ax=wrap(a.longitude-p.longitude)*kx, ay=(a.latitude-p.latitude)*k
            let vx=wrap(b.longitude-a.longitude)*kx, vy=(b.latitude-a.latitude)*k
            let n=vx*vx+vy*vy, t=n>0 ? min(1,max(0,-(ax*vx+ay*vy)/n)) : 0
            best=min(best,hypot(ax+t*vx,ay+t*vy))
        }
        return best
    }
    public mutating func suspendEvidence() { consecutive=0 }
    /// Returns one request ID, not an order to contact any service.
    public mutating func observe(_ fix: Fix, now: Date) -> UUID? {
        guard state == .guiding else { return nil }
        if let lastTime, fix.time<=lastTime { return nil } // no replays
        guard fix.isValid, abs(fix.point.latitude)<80, fix.accuracy<=policy.maxAccuracy,
              (0...policy.maxAge).contains(now.timeIntervalSince(fix.time)) else { consecutive=0;return nil }
        if let lastTime, fix.time.timeIntervalSince(lastTime)>policy.maxGap { consecutive=0 }
        lastTime=fix.time
        if distance(fix.point)-fix.accuracy>policy.meters { consecutive+=1 } else { consecutive=0 }
        guard consecutive>=policy.consecutive else { return nil }
        let id=UUID();state = .requesting(id);return id
    }
    @discardableResult public mutating func acceptReplacement(_ newShape: [GeoPoint], for id: UUID) -> Bool {
        guard state == .requesting(id) else { return false }
        guard Self.valid(newShape) else { state = .unavailable;return false }
        shape=newShape;lastTime=nil;consecutive=0;state = .guiding;return true
    }
    public mutating func failed(_ id: UUID) { if state == .requesting(id) { state = .unavailable } }
}

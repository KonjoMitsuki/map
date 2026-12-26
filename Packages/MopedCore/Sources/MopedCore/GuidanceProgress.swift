import Foundation

/// N03: metrics from an already matched position on an approved route. A fix
/// that has not been matched to an edge must not be passed in as progress.
public struct GuidanceProgress: Sendable {
    public enum Maneuver: Equatable, Sendable { case left, right, straight, arrive }
    public struct Leg: Sendable {
        public let edgeID: Int
        public let meters, seconds: Double
        /// Travel direction at the end of this leg.
        public let next: Maneuver
        public init(edgeID: Int, meters: Double, seconds: Double, next: Maneuver) {
            self.edgeID = edgeID; self.meters = meters; self.seconds = seconds; self.next = next
        }
    }
    public struct Display: Equatable, Sendable {
        public let next: Maneuver
        public let metersToManeuver, remainingMeters: Double
        public let arrivalEstimate: Date
        public let arrived: Bool
    }
    public struct Update: Sendable {
        public let display: Display
        public let speak: Maneuver?
    }
    public enum GuidanceError: Error { case invalidLegs, invalidProgress }
    private let legs: [Leg], tailMeters: [Double], tailSeconds: [Double]
    private var last: (index: Int, fraction: Double, time: Date)?
    private var announced = Set<Int>()
    public var speechEnabled = false
    public init(legs: [Leg]) throws {
        guard !legs.isEmpty, legs.last?.next == .arrive,
              legs.dropLast().allSatisfy({ $0.next != .arrive }),
              legs.allSatisfy({ $0.meters.isFinite && $0.seconds.isFinite && $0.meters > 0 && $0.seconds > 0 }) else { throw GuidanceError.invalidLegs }
        self.legs = legs
        var ms = Array(repeating:0.0,count:legs.count+1), ss = ms
        for i in legs.indices.reversed() {
            ms[i]=ms[i+1]+legs[i].meters; ss[i]=ss[i+1]+legs[i].seconds
            guard ms[i].isFinite, ss[i].isFinite else { throw GuidanceError.invalidLegs }
        }
        tailMeters=ms; tailSeconds=ss
    }
    /// Use leg index as well as edgeID so visiting the same edge twice is unambiguous.
    public mutating func update(leg i: Int, matchingEdge edgeID: Int, fraction f: Double, at time: Date) throws -> Update {
        guard legs.indices.contains(i), legs[i].edgeID == edgeID, (0...1).contains(f), time.timeIntervalSince1970.isFinite else { throw GuidanceError.invalidProgress }
        if let last {
            guard time >= last.time, i >= last.index,
                  i > last.index || f >= last.fraction else { throw GuidanceError.invalidProgress }
        }
        let remain = (1-f) * legs[i].meters, secs = (1-f) * legs[i].seconds + tailSeconds[i+1]
        let eta = time.addingTimeInterval(secs)
        guard eta.timeIntervalSince1970.isFinite else { throw GuidanceError.invalidProgress }
        last = (i,f,time)
        let arriving = i == legs.count-1 && f == 1
        let display = Display(next:legs[i].next,metersToManeuver:remain,remainingMeters:remain+tailMeters[i+1],arrivalEstimate:eta,arrived:arriving)
        // Caller receives a cue only at a matched route leg, never for raw off-route positions.
        // Arrival is spoken only upon arrival. No unsolicited system audio.
        let maySpeak = speechEnabled && (legs[i].next != .arrive || arriving)
        let speak = maySpeak && announced.insert(i).inserted ? legs[i].next : nil
        return Update(display:display,speak:speak)
    }
}

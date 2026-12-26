import Foundation

/// N02 / A04. Accepts facts for an explicitly matched directed edge, not a freehand
/// line near that road. No default permission from missing tags, no legal interpretation
/// of unstructured text, no claim about real restrictions when no road data is loaded.
public enum MopedEligibility {
    public enum RoadKind: Sendable { case ordinary, expressway, motorVehiclesOnly, unknown }
    public enum Rule: Sendable {
        case verifiedAllowed, prohibited, unknown, prohibitedDuring(WeeklyWindow)
    }
    public enum Verdict: Equatable, Sendable {
        case allowed, roadClassProhibited, vehicleProhibited, userExcluded, conditionalProhibition, unverified
    }
    public struct Evidence: Sendable {
        let sourceRevision: String, from: Date, until: Date
        public init?(revision:String, validFrom:Date, validUntil:Date) {
            guard !revision.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  validFrom.timeIntervalSince1970.isFinite, validUntil.timeIntervalSince1970.isFinite, validFrom<validUntil else { return nil }
            sourceRevision=revision;from=validFrom;until=validUntil
        }
    }
    /// ISO weekday 1=Monday…7=Sunday. Start/end are minutes after midnight JST.
    /// The weekday belongs to the opening time, including after-midnight closures.
    public struct WeeklyWindow: Sendable {
        let weekdays:Set<Int>, start:Int, end:Int
        public init?(isoWeekdays:Set<Int>,start:Int,end:Int) {
            guard !isoWeekdays.isEmpty, isoWeekdays.allSatisfy({(1...7).contains($0)}),
                  (0..<1440).contains(start), (0...1440).contains(end), start != end else { return nil }
            weekdays=isoWeekdays;self.start=start;self.end=end
        }
        fileprivate func overlaps(_ from:Date,_ until:Date) -> Bool {
            var calendar=Calendar(identifier:.gregorian)
            calendar.timeZone=TimeZone(secondsFromGMT:9*3600)!
            var day=calendar.startOfDay(for:from).addingTimeInterval(-86400)
            let last=calendar.startOfDay(for:until)
            while day<=last {
                let iso=(calendar.component(.weekday,from:day)+5)%7+1
                if weekdays.contains(iso) {
                    let begin=day.addingTimeInterval(Double(start*60))
                    let finish=day.addingTimeInterval(Double((end>start ? end:end+1440)*60))
                    // The search horizon includes its endpoint; closure itself is [begin, finish).
                    if from<finish && until>=begin { return true }
                }
                day=day.addingTimeInterval(86400)
            }
            return false
        }
    }
    public static func evaluate(road:RoadKind, rule:Rule, evidence:Evidence?, userExcluded:Bool, from:Date, through:Date) -> Verdict {
        if userExcluded { return .userExcluded }
        guard let evidence, from.timeIntervalSince1970.isFinite, through.timeIntervalSince1970.isFinite,
              from<=through, through.timeIntervalSince(from)<=7*86400, evidence.from<=from, through<evidence.until else { return .unverified }
        if road == .expressway || road == .motorVehiclesOnly { return .roadClassProhibited }
        if case .prohibited=rule { return .vehicleProhibited }
        guard road == .ordinary else { return .unverified }
        switch rule {
        case .verifiedAllowed: return .allowed
        case .unknown: return .unverified
        case .prohibited: return .vehicleProhibited
        case .prohibitedDuring(let w): return w.overlaps(from,through) ? .conditionalProhibition : .allowed
        }
    }
    /// Compute using edges whose permissions are known throughout the planning horizon.
    /// Does not pretend to solve a timetable by waiting for closed roads to reopen.
    public struct Segment: Sendable {
        let id,from,to:Int, meters,seconds:Double
        let road:RoadKind,rule:Rule,evidence:Evidence?
        public init(id:Int,from:Int,to:Int,meters:Double,seconds:Double,road:RoadKind,rule:Rule,evidence:Evidence?) {
            self.id=id;self.from=from;self.to=to;self.meters=meters;self.seconds=seconds;self.road=road;self.rule=rule;self.evidence=evidence
        }
    }
    public struct SearchResult: Sendable {
        public let candidate:OfflineRouting.Candidate?
        public let excludedByEdge:[Int:Verdict]
        public let exceedsCheckedHorizon:Bool
    }
    public static func search(nodes:Set<Int>,segments:[Segment],origin:Int,destination:Int,
                              start:Date,through horizon:Date,userExcluded:Set<Int>) throws -> SearchResult {
        guard start.timeIntervalSince1970.isFinite,horizon.timeIntervalSince1970.isFinite,
              (0...7*86400).contains(horizon.timeIntervalSince(start)) else { throw OfflineRouting.RouteError.invalidGraph }
        var excluded:[Int:Verdict]=[:]
        let edges=segments.map { e -> OfflineRouting.Edge in
            let v=evaluate(road:e.road,rule:e.rule,evidence:e.evidence,userExcluded:userExcluded.contains(e.id),from:start,through:horizon)
            if v != .allowed { excluded[e.id]=v }
            return .init(id:e.id,from:e.from,to:e.to,meters:e.meters,seconds:e.seconds,access:v == .allowed ? .verifiedPermitted : .prohibited)
        }
        let graph=try OfflineRouting(nodes:nodes,edges:edges)
        do {
            let candidate=try graph.candidate(from:origin,to:destination)
            let exceeds=candidate.estimatedSeconds>horizon.timeIntervalSince(start)
            return SearchResult(candidate:exceeds ? nil:candidate,excludedByEdge:excluded,exceedsCheckedHorizon:exceeds)
        } catch OfflineRouting.RouteError.noVerifiedRoute {
            return SearchResult(candidate:nil,excludedByEdge:excluded,exceedsCheckedHorizon:false)
        }
    }
}

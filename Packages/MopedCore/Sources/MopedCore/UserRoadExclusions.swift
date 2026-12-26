import Foundation

/// A04 -> N02: no nearest-road guessing. A binding must refer to the current
/// graph revision, mark geometry and a confirmed set of oriented edge IDs.
/// Not Codable until the real dataset's provenance and update rules are chosen.
public struct UserRoadExclusions: Sendable {
    public struct Binding: Sendable {
        public let markID:UUID, revision:String, originalGeometry:[GeoPoint], forward:Set<Int>, reverse:Set<Int>
        public init(mark:Mark,revision:String,forward:Set<Int>,reverse:Set<Int>) {
            markID=mark.id; originalGeometry=mark.points;self.revision=revision;self.forward=forward;self.reverse=reverse
        }
    }
    public enum Problem:Equatable,Sendable { case needsRoadMatch, needsConditionReview, staleOrInvalidBinding }
    public struct Result:Sendable {
        public let blockedEdges:Set<Int>, unresolved:[UUID:Problem]
    }
    public static func resolve(_ marks:[Mark], bindings:[Binding], graphRevision:String, knownEdges:Set<Int>) -> Result {
        let indexed=Dictionary(grouping:bindings,by:\.markID)
        var blocked=Set<Int>(), missing:[UUID:Problem]=[:]
        for mark in marks where mark.avoidanceRequested {
            guard mark.isValid else {missing[mark.id] = .staleOrInvalidBinding;continue}
            if let condition=mark.restriction?.condition,
               !condition.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                missing[mark.id] = .needsConditionReview;continue // Never parse a user's free text as an access permission.
            }
            guard let matches=indexed[mark.id], matches.count==1, let b=matches.first else {missing[mark.id] = .needsRoadMatch;continue}
            guard !graphRevision.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, b.revision==graphRevision,
                  b.originalGeometry==mark.points,
                  b.forward.union(b.reverse).isSubset(of:knownEdges) else {missing[mark.id] = .staleOrInvalidBinding;continue}
            let ids:Set<Int>
            switch mark.restriction?.direction ?? .both {
            case .both: ids=b.forward.union(b.reverse)
            case .drawn: ids=b.forward
            case .reverse: ids=b.reverse
            }
            guard !ids.isEmpty else {missing[mark.id] = .needsRoadMatch;continue}
            blocked.formUnion(ids)
        }
        return Result(blockedEdges:blocked,unresolved:missing)
    }
    public enum Plan:Sendable {
        case review([UUID:Problem]), checked(MopedEligibility.SearchResult)
    }
    public static func plan(marks:[Mark], bindings:[Binding], graphRevision:String, nodes:Set<Int>,
                            segments:[MopedEligibility.Segment], origin:Int,destination:Int,
                            start:Date,through horizon:Date) throws -> Plan {
        let permits=resolve(marks,bindings:bindings,graphRevision:graphRevision,knownEdges:Set(segments.map(\.id)))
        guard permits.unresolved.isEmpty else {return .review(permits.unresolved)}
        return .checked(try MopedEligibility.search(nodes:nodes,segments:segments,origin:origin,destination:destination,start:start,through:horizon,userExcluded:permits.blockedEdges))
    }
}

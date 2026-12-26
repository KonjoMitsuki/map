import Foundation

/// Directed edge states preserve turn-specific restrictions. Virtual endpoints never
/// create a "legal" turn between two individually usable roads without evidence.
public struct LocalCourse: Sendable {
    public let edges:[LocalRoadPack.Edge], shape:[GeoPoint], legs:[GuidanceProgress.Leg]
    public let validThrough:Date
    public enum Problem:Error {case expired, unavailable, endpoint, horizon}
    public static func node(near point:GeoPoint,in pack:LocalRoadPack,accuracy:Double)->Int? {
        guard point.isValid,accuracy.isFinite,(0...25).contains(accuracy) else{return nil}
        let nearby=pack.nodes.map{($0.id,$0.point.meters(to:point))}.filter{$0.1<=max(12,accuracy)}.sorted{$0.1<$1.1}
        guard let first=nearby.first,nearby.count==1 || nearby[1].1-first.1>max(3,accuracy) else{return nil}
        return first.0
    }
    public static func make(pack:LocalRoadPack,from origin:Int,to end:Int,at start:Date,
                            excluded:Set<Int> = []) throws ->Self {
        try pack.validate()
        let horizon=start.addingTimeInterval(1800)
        guard pack.sources.allSatisfy({$0.validFrom<=start && horizon<$0.validUntil}) else {throw Problem.expired}
        let ns=Dictionary(uniqueKeysWithValues:pack.nodes.map{($0.id,$0.point)})
        guard origin != end,ns[origin] != nil,ns[end] != nil else {throw Problem.endpoint}
        let source=pack.sources.first{$0.role == .restrictions}!
        let evidence=MopedEligibility.Evidence(revision:source.revision,validFrom:source.validFrom,validUntil:source.validUntil)
        let legal=pack.edges.filter { e in
            let kind:MopedEligibility.RoadKind
            switch e.category {case .ordinary:kind = .ordinary;case .unknown:kind = .unknown;case .expressway:kind = .expressway;case .motorVehiclesOnly:kind = .motorVehiclesOnly}
            let rule:MopedEligibility.Rule
            switch e.access {
            case .permitted:rule = .verifiedAllowed;case .prohibited:rule = .prohibited;case .unknown:rule = .unknown
            case .conditional:
                guard let c=e.closure,let w=MopedEligibility.WeeklyWindow(isoWeekdays:Set(c.days),start:c.startMinute,end:c.endMinute) else{return false}
                rule = .prohibitedDuring(w)
            }
            return MopedEligibility.evaluate(road:kind,rule:rule,evidence:evidence,userExcluded:excluded.contains(e.id),from:start,through:horizon) == .allowed
        }
        let state=Dictionary(uniqueKeysWithValues:legal.enumerated().map{($1.id,$0+1)})
        let byID=Dictionary(uniqueKeysWithValues:legal.map{($0.id,$0)})
        let sink=legal.count+1
        var arcs:[OfflineRouting.Edge]=[], original:[LocalRoadPack.Edge]=[]
        func append(_ from:Int,_ edge:LocalRoadPack.Edge){
            let meters=ns[edge.from]!.meters(to:ns[edge.to]!)
            arcs.append(.init(id:original.count,from:from,to:edge.to==end ? sink:state[edge.id]!,meters:meters,seconds:edge.seconds,access:.verifiedPermitted))
            original.append(edge)
        }
        for e in legal where e.from==origin {append(0,e)}
        var turns:[[Int]:GuidanceProgress.Maneuver]=[:]
        for t in pack.turns {
            guard let e=byID[t.incoming],e.to != end,let next=byID[t.outgoing],e.id != next.id else{continue}
            let m:GuidanceProgress.Maneuver
            switch t.move {case .left:m = .left;case .right:m = .right;case .straight:m = .straight;case .unsupported,.prohibited:continue}
            turns[[e.id,next.id]]=m;append(state[e.id]!,next)
        }
        let graph=try OfflineRouting(nodes:Set(0...sink),edges:arcs)
        let candidate=try graph.candidate(from:0,to:sink)
        guard candidate.estimatedSeconds<=1800 else {throw Problem.horizon}
        let es=candidate.edgeIDs.map{original[$0]}
        let legs=es.enumerated().map{ i,e in
            let m=ns[e.from]!.meters(to:ns[e.to]!)
            return GuidanceProgress.Leg(edgeID:e.id,meters:m,seconds:max(e.seconds,m*0.12),next:i+1<es.count ? turns[[e.id,es[i+1].id]]! : .arrive)
        }
        return Self(edges:es,shape:[ns[origin]!]+es.map{ns[$0.to]!},legs:legs,validThrough:horizon)
    }
}
extension LocalRoadPack {
    /// Entirely invented near the coordinate origin. Never supplied to a live map provider.
    public static var demonstration:Self {
        let rev="fixture-1"
        func s(_ r:Source.Role)->Source {Source(role:r,name:"架空コース",revision:rev,attribution:"MopedMap synthetic fixture",license:"Project test fixture",url:"https://example.invalid/fixture",validFrom:Date(timeIntervalSince1970:0),validUntil:Date(timeIntervalSince1970:4102444800))}
        func e(_ id:Int,_ a:Int,_ b:Int,_ sec:Double,_ cat:Edge.Category = .ordinary,_ access:Edge.Access = .permitted)->Edge {Edge(id:id,from:a,to:b,seconds:sec,category:cat,access:access,closure:nil,regulationRevision:rev)}
        func t(_ a:Int,_ b:Int,_ m:Turn.Move)->Turn{Turn(incoming:a,outgoing:b,move:m)}
        return Self(format:1,id:"practice",revision:rev,title:"架空の交差点",synthetic:true,sources:[s(.roads),s(.restrictions)],
            nodes:[Node(id:1,point:GeoPoint(0,0)),Node(id:2,point:GeoPoint(0,0.001)),Node(id:3,point:GeoPoint(0.001,0.001)),Node(id:4,point:GeoPoint(0.001,0.002)),Node(id:5,point:GeoPoint(0,0.002))],
            edges:[e(10,1,2,20),e(11,2,3,20),e(12,3,4,20),e(20,2,5,32),e(21,5,4,32),e(30,1,4,1,.expressway),e(31,1,4,1,.ordinary,.unknown)],
            turns:[t(10,11,.left),t(11,12,.right),t(10,20,.straight),t(20,21,.left)])
    }
}

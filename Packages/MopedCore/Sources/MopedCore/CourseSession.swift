import Foundation

/// Foreground navigation only. Missing, ambiguous or invalid fixes never advance a
/// maneuver. Simulation and live callers feed exactly the same state machine.
public struct CourseSession:Sendable {
    public enum Outcome:Equatable,Sendable {case waiting,matched,replanned,arrived,stopped}
    public private(set) var course:LocalCourse
    public private(set) var display:GuidanceProgress.Display?
    public private(set) var guidancePoint:GeoPoint?
    public private(set) var outcome:Outcome = .waiting
    public private(set) var spoken:GuidanceProgress.Maneuver?
    public var voice=false
    public private(set) var index=0
    private var fraction=0.0,lastTime:Date?,progress:GuidanceProgress,monitor:DeviationMonitor
    private struct PhysicalSegment:Sendable {
        let from,to:Int,a,b:GeoPoint,minLatitude,maxLatitude:Double
    }
    private let segments:[PhysicalSegment]
    private let pack:LocalRoadPack,end:Int,excluded:Set<Int>
    public init(pack:LocalRoadPack,from:Int,to:Int,at now:Date,excluding:Set<Int>=[]) throws {
        self.pack=pack;end=to;excluded=excluding
        let route=try LocalCourse.make(pack:pack,from:from,to:to,at:now,excluded:excluding)
        let coords=Dictionary(uniqueKeysWithValues:pack.nodes.map{($0.id,$0.point)})
        segments=pack.edges.map{ e in
            let a=coords[e.from]!,b=coords[e.to]!
            return PhysicalSegment(from:e.from,to:e.to,a:a,b:b,minLatitude:min(a.latitude,b.latitude),maxLatitude:max(a.latitude,b.latitude))
        }.sorted{$0.minLatitude<$1.minLatitude}
        course=route;progress=try GuidanceProgress(legs:route.legs)
        monitor=DeviationMonitor(shape:route.shape,policy:.init(meters:25,maxAccuracy:20,consecutive:3,maxGap:15,maxAge:10)!)!
    }
    public mutating func observe(_ fix:Fix,now:Date) {
        spoken=nil
        guard outcome != .stopped,outcome != .arrived else{return}
        guard now<course.validThrough else{outcome = .stopped;display=nil;return}
        guard fix.isValid, fix.accuracy<=20,(0...10).contains(now.timeIntervalSince(fix.time)),
              lastTime.map({fix.time>$0}) ?? true else{monitor.suspendEvidence();outcome = .waiting;display=nil;return}
        lastTime=fix.time
        if let id=monitor.observe(fix,now:now) {
            guard let node=LocalCourse.node(near:fix.point,in:pack,accuracy:fix.accuracy),
                  let replacement=try? LocalCourse.make(pack:pack,from:node,to:end,at:now,excluded:excluded),
                  let next=try? GuidanceProgress(legs:replacement.legs),monitor.acceptReplacement(replacement.shape,for:id) else {
                monitor.failed(id);outcome = .stopped;display=nil;return
            }
            course=replacement;progress=next;index=0;fraction=0;guidancePoint=nil;display=nil;outcome = .replanned;return
        }
        struct Candidate {var i:Int;var hit:RoadMatch.Hit}
        // Do not skip untravelled maneuver(s), jump to a parallel stretch, or accept jitter backwards.
        var possible:[Candidate]=[]
        for i in index...min(index+1,course.edges.count-1) where i==index || fraction>=0.75 {
            guard let h=RoadMatch.project(fix.point,from:course.shape[i],to:course.shape[i+1],id:course.edges[i].id),
                  h.offsetMeters<=min(25,8+fix.accuracy) else{continue}
            if i==index && h.fraction+0.04<fraction{continue}
            possible.append(Candidate(i:i,hit:h))
        }
        possible.sort{$0.hit.offsetMeters<$1.hit.offsetMeters}
        guard var selected=possible.first else {display=nil;outcome = .waiting;return}
        if possible.count>1,abs(possible[0].hit.offsetMeters-possible[1].hit.offsetMeters)<=max(2,fix.accuracy) {
            // At a shared node maintain the current leg until the outgoing leg is clear.
            guard fix.point.meters(to:course.shape[index+1])<=max(5,fix.accuracy),
                  let current=possible.first(where:{$0.i==index}) else{display=nil;outcome = .waiting;return}
            selected=current
        }
        // The matched path is not the only road on the ground. Nearby parallel,
        // prohibited and unclassified roads can explain the same GPS fix.
        let target=course.edges[selected.i], band=min(25,8+fix.accuracy)/110000
        let ends=Set([target.from,target.to])
        for other in segments {
            if other.minLatitude>fix.point.latitude+band {break}
            if other.maxLatitude<fix.point.latitude-band {continue}
            let physical=Set([other.from,other.to])
            if physical==ends {continue}
            // The actual shared junction is not a second carriageway.
            if ends.contains(other.from) && fix.point.meters(to:other.a)<=max(5,fix.accuracy) {continue}
            if ends.contains(other.to) && fix.point.meters(to:other.b)<=max(5,fix.accuracy) {continue}
            guard let alternative=RoadMatch.project(fix.point,from:other.a,to:other.b,id:0) else{continue}
            if alternative.offsetMeters<=selected.hit.offsetMeters+max(2,fix.accuracy) {
                display=nil;outcome = .waiting;return
            }
        }
        var f=selected.i==index ? max(fraction,selected.hit.fraction):selected.hit.fraction
        if selected.i==course.edges.count-1 && fix.point.meters(to:course.shape.last!)<=max(3,min(6,fix.accuracy)) {f=1}
        else if selected.i==course.edges.count-1 {f=min(f,0.99999)}
        progress.speechEnabled=voice
        guard let update=try? progress.update(leg:selected.i,matchingEdge:selected.hit.edgeID,fraction:f,at:fix.time) else{display=nil;outcome = .waiting;return}
        index=selected.i;fraction=f;display=update.display;spoken=update.speak;guidancePoint=selected.hit.point
        outcome=update.display.arrived ? .arrived:.matched
    }
}

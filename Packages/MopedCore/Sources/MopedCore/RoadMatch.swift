import Foundation

/// WGS84 projection onto a short directed road segment. Metres use a local
/// tangent approximation; this is not a global survey/GIS algorithm.
public enum RoadMatch {
    public struct Hit:Equatable,Sendable {
        public let edgeID:Int, fraction:Double, offsetMeters:Double, point:GeoPoint
    }
    public enum Choice:Equatable,Sendable {case none,ambiguous,one(Hit)}
    public static func project(_ p:GeoPoint, from a:GeoPoint,to b:GeoPoint,id:Int) -> Hit? {
        guard [p,a,b].allSatisfy({$0.isValid && abs($0.latitude)<80}),a != b else {return nil}
        func wrap(_ x:Double)->Double {x-360*((x+180)/360).rounded(.down)}
        let scale=6371008.8*Double.pi/180, sx=scale*cos(a.latitude * .pi/180)
        let dx=wrap(b.longitude-a.longitude)*sx,dy=(b.latitude-a.latitude)*scale
        let px=wrap(p.longitude-a.longitude)*sx,py=(p.latitude-a.latitude)*scale
        let squared=dx*dx+dy*dy
        guard squared>0,squared<=10000*10000 else{return nil}
        let f=max(0,min(1,(px*dx+py*dy)/squared))
        return Hit(edgeID:id,fraction:f,offsetMeters:hypot(px-f*dx,py-f*dy),
                   point:GeoPoint(a.latitude+f*(b.latitude-a.latitude),wrap(a.longitude+f*wrap(b.longitude-a.longitude))))
    }
    /// Separate parallel roads are ambiguous when within the accuracy margin.
    /// Opposite directions of the same physical segment are returned by the planner,
    /// not chosen here by arbitrary ID.
    public static func along(_ p:GeoPoint, segments:[(id:Int,a:GeoPoint,b:GeoPoint)],radius:Double, ambiguity:Double) -> Choice {
        guard radius.isFinite,radius>=0,ambiguity.isFinite,ambiguity>=0 else{return .none}
        let hits=segments.compactMap {project(p,from:$0.a,to:$0.b,id:$0.id)}.filter {$0.offsetMeters<=radius}.sorted {($0.offsetMeters,$0.edgeID)<($1.offsetMeters,$1.edgeID)}
        guard let first=hits.first else{return .none}
        if let other=hits.dropFirst().first,other.offsetMeters-first.offsetMeters<=ambiguity{return .ambiguous}
        return .one(first)
    }
}

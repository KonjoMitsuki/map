import Foundation

/// An offline schema, not a source of official traffic restrictions. No fetching
/// code exists here. Successfully decoding a file never authorizes real-world navigation.
public struct LocalRoadPack: Codable, Sendable {
    public struct Source: Codable, Sendable {
        public enum Role:String,Codable,Sendable {case roads, restrictions}
        public let role:Role, name:String, revision:String, attribution:String, license:String, url:String
        public let validFrom:Date, validUntil:Date
    }
    public struct Node: Codable, Sendable { public let id:Int, point:GeoPoint }
    public struct Closure: Codable, Sendable {public let days:[Int], startMinute:Int, endMinute:Int}
    public struct Edge: Codable, Sendable {
        public enum Category:String,Codable,Sendable {case ordinary,expressway,motorVehiclesOnly,unknown}
        public enum Access:String,Codable,Sendable {case permitted,prohibited,unknown,conditional}
        public let id:Int, from:Int, to:Int, seconds:Double, category:Category, access:Access
        public let closure:Closure?, regulationRevision:String
    }
    public struct Turn: Codable, Sendable {
        public enum Move:String,Codable,Sendable {case straight,left,right,unsupported,prohibited}
        public let incoming:Int,outgoing:Int,move:Move
    }
    public let format:Int, id:String, revision:String, title:String, synthetic:Bool
    public let sources:[Source], nodes:[Node], edges:[Edge], turns:[Turn]
    public static let limit = 8*1024*1024
    public enum PackError:Error,Equatable {case size,schema,source,topology}

    public static func read(_ url:URL) throws -> Data {
        let file=try FileHandle(forReadingFrom:url);defer {try? file.close()}
        return try BackupFileInput.collect(limit:limit) { try file.read(upToCount:$0) }
    }
    public static func decode(_ raw:Data) throws -> Self {
        guard !raw.isEmpty,raw.count<=limit else {throw PackError.size}
        let d=JSONDecoder();d.dateDecodingStrategy = .iso8601
        let pack=try d.decode(Self.self,from:raw)
        try pack.validate();return pack
    }
    public func validate() throws {
        func safe(_ s:String,_ max:Int=160) -> Bool {
            !s.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && s.utf8.count<=max && s.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
        }
        guard format==1,safe(id,64),safe(revision,100),safe(title),sources.count==2,
              (2...50_000).contains(nodes.count),(1...100_000).contains(edges.count),turns.count<=200_000 else {throw PackError.schema}
        guard Set(sources.map(\.role))==[.roads,.restrictions] else {throw PackError.source}
        for s in sources {
            guard safe(s.name),safe(s.revision),safe(s.attribution,500),safe(s.license),
                  (URLComponents(string:s.url).map { $0.scheme=="https" && $0.host != nil && $0.user==nil && $0.password==nil })==true,
                  s.validFrom<s.validUntil else {throw PackError.source}
        }
        let regulation=sources.first {$0.role == .restrictions}!
        var positions:[Int:GeoPoint]=[:]
        for n in nodes {
            guard positions[n.id]==nil,n.point.isValid,abs(n.point.latitude)<80 else {throw PackError.topology}
            positions[n.id]=n.point
        }
        var lookup:[Int:Edge]=[:]
        for e in edges {
            guard lookup[e.id]==nil, let a=positions[e.from],let b=positions[e.to], a != b,
                  (0.01...10_000).contains(a.meters(to:b)),e.seconds.isFinite,e.seconds>0,
                  e.regulationRevision==regulation.revision else {throw PackError.topology}
            if e.access == .conditional {
                guard let c=e.closure,MopedEligibility.WeeklyWindow(isoWeekdays:Set(c.days),start:c.startMinute,end:c.endMinute) != nil else {throw PackError.topology}
            } else if e.closure != nil {throw PackError.topology}
            lookup[e.id]=e
        }
        var pairs=Set<[Int]>()
        for t in turns {
            guard let a=lookup[t.incoming],let b=lookup[t.outgoing],a.to==b.from,
                  pairs.insert([a.id,b.id]).inserted else {throw PackError.topology}
        }
    }

    public enum Origin: Sendable {case bundledDemonstration, file}
    public enum Availability:Equatable,Sendable {case simulationOnly, unverifiedFile, expired, approvedOffline}
    /// Manifest fields cannot elevate trust. vettedDigest is a caller's independent,
    /// exact-byte allowlist match (not a string taken from the JSON or a user checkbox).
    public func availability(origin:Origin,vettedDigest:Bool,at date:Date) -> Availability {
        if synthetic { return origin == .bundledDemonstration ? .simulationOnly : .unverifiedFile }
        guard vettedDigest else {return .unverifiedFile}
        guard sources.allSatisfy({$0.validFrom<=date && date<$0.validUntil}) else {return .expired}
        return .approvedOffline
    }
}

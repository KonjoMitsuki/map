import Foundation

/// N01 backend only. No network, no persistence, no data-loader and no production map.
/// IDs represent graph nodes, not a nearest-road match for arbitrary GPS coordinates.
public struct OfflineRouting: Sendable {
    public enum Access: Sendable { case verifiedPermitted, prohibited, unknown }
    public struct Edge: Equatable, Sendable {
        public let id, from, to: Int
        public let meters, seconds: Double
        public let access: Access
        public init(id: Int, from: Int, to: Int, meters: Double, seconds: Double, access: Access) {
            self.id = id; self.from = from; self.to = to; self.meters = meters; self.seconds = seconds; self.access = access
        }
    }
    public struct Candidate: Equatable, Sendable {
        public let edgeIDs: [Int]
        public let distanceMeters, estimatedSeconds: Double
    }
    public enum RouteError: Error, Equatable { case invalidGraph, unknownEndpoint, sameEndpoint, noVerifiedRoute }
    private let nodes: Set<Int>
    private let outgoing: [Int:[Edge]]
    public init(nodes: Set<Int>, edges: [Edge]) throws {
        var ids = Set<Int>()
        var groups: [Int:[Edge]] = [:]
        for edge in edges {
            guard ids.insert(edge.id).inserted, nodes.contains(edge.from), nodes.contains(edge.to), edge.from != edge.to,
                  edge.meters.isFinite, edge.meters > 0, edge.seconds.isFinite, edge.seconds > 0 else { throw RouteError.invalidGraph }
            groups[edge.from,default:[]].append(edge)
        }
        self.nodes = nodes
        self.outgoing = groups.mapValues { $0.sorted { $0.id < $1.id } }
    }
    /// Fastest of usable directed paths. Duration has a lower bound based on a 30 km/h speed ceiling; edge
    /// costs may include slower speeds, junctions and stops. Never a guarantee of access.
    public func candidate(from start: Int, to end: Int, excluding blocked: Set<Int> = []) throws -> Candidate {
        guard nodes.contains(start), nodes.contains(end) else { throw RouteError.unknownEndpoint }
        guard start != end else { throw RouteError.sameEndpoint }
        var queue = Queue()
        queue.push((0,start))
        var best = [start:0.0]
        var back: [Int:Edge] = [:]
        while let (time, u) = queue.pop() {
            guard time == best[u] else { continue }
            if u == end { break }
            for e in outgoing[u] ?? [] where e.access == .verifiedPermitted && !blocked.contains(e.id) {
                let cost = max(e.seconds,e.meters * 0.12) // 3,600 s / 30,000 m
                let next = time + cost
                guard next.isFinite, next < (best[e.to] ?? .infinity) else { continue }
                best[e.to] = next; back[e.to] = e; queue.push((next,e.to))
            }
        }
        guard let duration = best[end] else { throw RouteError.noVerifiedRoute }
        var ids: [Int] = [], distance = 0.0, n = end
        while n != start {
            guard let edge = back[n] else { throw RouteError.noVerifiedRoute }
            ids.append(edge.id); distance += edge.meters; n = edge.from
        }
        guard distance.isFinite else { throw RouteError.invalidGraph }
        return Candidate(edgeIDs:ids.reversed(),distanceMeters:distance,estimatedSeconds:duration)
    }
    private struct Queue {
        typealias Entry = (Double,Int)
        var items: [Entry] = []
        mutating func push(_ x: Entry) {
            var i = items.count; items.append(x)
            while i > 0 {
                let p = (i-1)/2
                guard items[i] < items[p] else { break }
                items.swapAt(i,p); i = p
            }
        }
        mutating func pop() -> Entry? {
            guard let first = items.first, let last = items.popLast() else { return nil }
            if !items.isEmpty {
                items[0] = last; var i = 0
                while i*2+1 < items.count {
                    let l = i*2+1, r = l+1
                    let c = r < items.count && items[r] < items[l] ? r : l
                    guard items[c] < items[i] else { break }
                    items.swapAt(c,i); i = c
                }
            }
            return first
        }
    }
}

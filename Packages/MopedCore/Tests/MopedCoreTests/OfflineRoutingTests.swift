import XCTest
@testable import MopedCore

final class OfflineRoutingTests: XCTestCase {
    typealias G = OfflineRouting
    func edge(_ id:Int, _ from:Int, _ to:Int, _ m:Double, _ sec:Double, _ a:G.Access = .verifiedPermitted) -> G.Edge {
        G.Edge(id:id,from:from,to:to,meters:m,seconds:sec,access:a)
    }
    func testDirectedChoicesWithUnsafeShortcutsAndUserExclusion() throws {
        let graph = try G(nodes:[0,1,2,3],edges:[
            edge(11,0,1,100,4),edge(12,1,3,100,8), // 200m -> at least 24s
            edge(21,0,2,80,20),edge(22,2,3,140,20),
            edge(9,0,3,10,2,.unknown),edge(10,0,3,8,1,.prohibited)])
        let route = try graph.candidate(from:0,to:3)
        XCTAssertEqual(route.edgeIDs,[11,12]); XCTAssertEqual(route.distanceMeters,200); XCTAssertEqual(route.estimatedSeconds,24)
        XCTAssertEqual(try graph.candidate(from:0,to:3,excluding:[12]).edgeIDs,[21,22])
        XCTAssertThrowsError(try graph.candidate(from:0,to:3,excluding:[12,22])) { XCTAssertEqual($0 as? G.RouteError,.noVerifiedRoute) }
        XCTAssertThrowsError(try graph.candidate(from:3,to:0))
    }
    func testMalformedGraphAndEndpointFailClosed() throws {
        for bad in [edge(1,0,0,100,1),edge(1,0,2,100,1),edge(1,0,1,.nan,1),edge(1,0,1,1,-1),edge(1,0,1,20,.infinity)] {
            XCTAssertThrowsError(try G(nodes:[0,1],edges:[bad]))
        }
        XCTAssertThrowsError(try G(nodes:[0,1],edges:[edge(1,0,1,100,20),edge(1,1,0,100,20)]))
        let empty = try G(nodes:[0,1],edges:[])
        XCTAssertThrowsError(try empty.candidate(from:0,to:0)) { XCTAssertEqual($0 as? G.RouteError,.sameEndpoint) }
        XCTAssertThrowsError(try empty.candidate(from:9,to:1)) { XCTAssertEqual($0 as? G.RouteError,.unknownEndpoint) }
        XCTAssertThrowsError(try empty.candidate(from:0,to:1)) { XCTAssertEqual($0 as? G.RouteError,.noVerifiedRoute) }
    }
    func testChoosesFastestRatherThanShortestAndDeterministicTie() throws {
        let es = [edge(22,0,1,10,100),edge(12,0,1,10,100),edge(7,0,2,100,15),edge(8,2,1,100,15),edge(9,1,0,1,1)]
        for order in [es,Array(es.reversed())] {
            let g = try G(nodes:[0,1,2],edges:order)
            XCTAssertEqual(try g.candidate(from:0,to:1).edgeIDs,[7,8])
            XCTAssertEqual(try g.candidate(from:0,to:1,excluding:[8]).edgeIDs,[12])
        }
    }
    func testSmallGraphsAgainstIndependentEnumeratedPaths() throws {
        // No coordinates or external datasets. Check all ordered node pairs using an exhaustive oracle.
        for seed in 1...12 {
            let nodes = Set(0..<5)
            var edges: [G.Edge] = []
            for u in 0..<5 { for v in 0..<5 where u != v {
                let k = seed * 7 + u * 13 + v * 19 + u * v * seed
                if k % 4 != 0 { edges.append(edge(5*u+v,u,v,Double(k % 150 + 1),Double(k % 35 + 1), k % 7 == 0 ? .unknown : .verifiedPermitted)) }
            } }
            let graph = try G(nodes:nodes, edges:edges)
            for start in nodes { for end in nodes where start != end {
                func paths(_ node:Int, seen:Set<Int>) -> Double? {
                    if node == end { return 0 }
                    return edges.filter { $0.from == node && $0.access == .verifiedPermitted && !seen.contains($0.to) }.compactMap { e in
                        paths(e.to,seen:seen.union([e.to])).map { max(e.seconds,e.meters*0.12)+$0 }
                    }.min()
                }
                if let expected = paths(start,seen:[start]) {
                    XCTAssertEqual(try graph.candidate(from:start,to:end).estimatedSeconds,expected,accuracy:1e-8)
                } else { XCTAssertThrowsError(try graph.candidate(from:start,to:end)) }
            } }
        }
    }
}

import XCTest
@testable import MopedCore
final class CourseSessionTests:XCTestCase {
    let p=LocalRoadPack.demonstration,t=Date(timeIntervalSince1970:1780000000)
    func testWalkProjectSpeakAndArriveOnlyAtEnd()throws {
        var s=try CourseSession(pack:p,from:1,to:4,at:t)
        var cues:[GuidanceProgress.Maneuver]=[];s.voice=true
        for (i,point) in [GeoPoint(0,0),GeoPoint(0,0.0005),GeoPoint(0,0.001),GeoPoint(0.0005,0.001),GeoPoint(0.00065,0.001),GeoPoint(0.001,0.001),GeoPoint(0.001,0.0015),GeoPoint(0.001,0.002)].enumerated() {
            let now=t.addingTimeInterval(Double(i)*8);s.observe(Fix(time:now,point:point,accuracy:3),now:now)
            if let cue=s.spoken {cues.append(cue)}
            if i==3 { // The synthetic expressway diagonally crosses this point.
                XCTAssertEqual(s.outcome,.waiting);XCTAssertNil(s.display)
            } else if i<7 {XCTAssertFalse(s.display?.arrived ?? true)}
        }
        XCTAssertEqual(cues,[.left,.right,.arrive]);XCTAssertEqual(s.outcome,.arrived)
    }
    func testDeviationReplansFromRecognizedJunctionAndStopsElsewhere()throws {
        for (pt,expected) in [(GeoPoint(0,0.002), CourseSession.Outcome.replanned),(GeoPoint(-0.001,0.003),.stopped)] {
            var s=try CourseSession(pack:p,from:1,to:4,at:t)
            for i in 1...3 {let now=t.addingTimeInterval(Double(i));s.observe(.init(time:now,point:pt,accuracy:3),now:now);if i<3{XCTAssertEqual(s.outcome,.waiting)}}
            XCTAssertEqual(s.outcome,expected);XCTAssertNil(s.display)
            if expected == .replanned { XCTAssertEqual(s.course.edges.map(\.id),[21]) }
        }
    }
    func testAdjacentUnverifiedRoadAlsoDefeatsFixMatching()throws {
        let enc=JSONEncoder();enc.dateEncodingStrategy = .iso8601
        var raw=try XCTUnwrap(JSONSerialization.jsonObject(with:enc.encode(p)) as? [String:Any])
        var nodes=try XCTUnwrap(raw["nodes"] as? [[String:Any]])
        nodes.append(["id":6,"point":["latitude":0.00001,"longitude":0]])
        nodes.append(["id":7,"point":["latitude":0.00001,"longitude":0.001]])
        var edges=try XCTUnwrap(raw["edges"] as? [[String:Any]])
        edges.append(["id":44,"from":6,"to":7,"seconds":20,"category":"unknown","access":"unknown","regulationRevision":"fixture-1"])
        raw["nodes"]=nodes;raw["edges"]=edges
        let parallel=try LocalRoadPack.decode(JSONSerialization.data(withJSONObject:raw))
        var s=try CourseSession(pack:parallel,from:1,to:4,at:t)
        s.observe(.init(time:t,point:GeoPoint(0,0.0005),accuracy:3),now:t)
        XCTAssertEqual(s.outcome,.waiting);XCTAssertNil(s.display);XCTAssertNil(s.spoken)
    }
    func testPoorAccuracyBreaksASequenceOfOffRouteEvidence()throws {
        var s=try CourseSession(pack:p,from:1,to:4,at:t)
        for (i,acc) in [3.0,3,30,3,3,3].enumerated() {
            let now=t.addingTimeInterval(Double(i))
            s.observe(.init(time:now,point:GeoPoint(0,0.002),accuracy:acc),now:now)
            XCTAssertEqual(s.outcome,i==5 ? .replanned:.waiting)
        }
    }
    func testOldInaccurateFutureFixesAndHorizonExpiryNeverGuide()throws {
        var s=try CourseSession(pack:p,from:1,to:4,at:t)
        for (d,a) in [(-20.0,3.0),(0,31),(5,3)] {
            s.observe(.init(time:t.addingTimeInterval(d),point:p.nodes[0].point,accuracy:a),now:t)
            XCTAssertEqual(s.outcome,.waiting);XCTAssertNil(s.display);XCTAssertNil(s.spoken)
        }
        let end=t.addingTimeInterval(1800)
        s.observe(.init(time:end,point:p.nodes[0].point,accuracy:3),now:end)
        XCTAssertEqual(s.outcome,.stopped)
    }
}

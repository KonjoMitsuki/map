import XCTest
@testable import MopedCore
final class CourseSessionTests:XCTestCase {
    let p=LocalRoadPack.demonstration,t=Date(timeIntervalSince1970:1780000000)
    func testWalkProjectSpeakAndArriveOnlyAtEnd()throws {
        var s=try CourseSession(pack:p,from:1,to:4,at:t)
        var cues:[GuidanceProgress.Maneuver]=[];s.voice=true
        for (i,point) in [GeoPoint(0,0),GeoPoint(0,0.0005),GeoPoint(0,0.001),GeoPoint(0.0005,0.001),GeoPoint(0.001,0.001),GeoPoint(0.001,0.0015),GeoPoint(0.001,0.002)].enumerated() {
            let now=t.addingTimeInterval(Double(i)*8);s.observe(Fix(time:now,point:point,accuracy:3),now:now)
            if let cue=s.spoken {cues.append(cue)}
            if i<6 {XCTAssertFalse(s.display?.arrived ?? true)}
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

import XCTest
@testable import MopedCore
final class GuidanceProgressTests: XCTestCase {
    typealias P = GuidanceProgress
    let now = Date(timeIntervalSince1970:1000)
    let legs: [P.Leg] = [.init(edgeID:1,meters:100,seconds:20,next:.right),.init(edgeID:2,meters:80,seconds:10,next:.left),.init(edgeID:1,meters:100,seconds:15,next:.arrive)]
    func testMetricsSpeechToggleAndRepeatedRoadID() throws {
        var p = try P(legs:legs)
        var u = try p.update(leg:0,matchingEdge:1,fraction:0.5,at:now)
        XCTAssertEqual(u.display.next,.right); XCTAssertEqual(u.display.metersToManeuver,50)
        XCTAssertEqual(u.display.remainingMeters,230); XCTAssertEqual(u.display.arrivalEstimate,now.addingTimeInterval(35)); XCTAssertNil(u.speak)
        p.speechEnabled=true
        u = try p.update(leg:0,matchingEdge:1,fraction:0.5,at:now); XCTAssertEqual(u.speak,.right)
        XCTAssertNil(try p.update(leg:0,matchingEdge:1,fraction:0.7,at:now).speak)
        XCTAssertEqual(try p.update(leg:1,matchingEdge:2,fraction:0,at:now).speak,.left)
        XCTAssertNil(try p.update(leg:2,matchingEdge:1,fraction:0.99,at:now).speak)
        u = try p.update(leg:2,matchingEdge:1,fraction:1,at:now)
        XCTAssertEqual(u.speak,.arrive); XCTAssertEqual(u.display.remainingMeters,0); XCTAssertEqual(u.display.arrivalEstimate,now); XCTAssertTrue(u.display.arrived)
        XCTAssertNil(try p.update(leg:2,matchingEdge:1,fraction:1,at:now).speak)
    }
    func testRejectWrongEdgeOrOrderOrInvalidInput() throws {
        XCTAssertThrowsError(try P(legs:[])); XCTAssertThrowsError(try P(legs:[legs[0]])); XCTAssertThrowsError(try P(legs:[legs[2],legs[2]]))
        var p=try P(legs:legs)
        _ = try p.update(leg:1,matchingEdge:2,fraction:0.4,at:now)
        XCTAssertThrowsError(try p.update(leg:0,matchingEdge:1,fraction:1,at:now))
        XCTAssertThrowsError(try p.update(leg:1,matchingEdge:2,fraction:0.1,at:now))
        XCTAssertThrowsError(try p.update(leg:2,matchingEdge:1,fraction:0,at:now.addingTimeInterval(-1)))
        XCTAssertThrowsError(try p.update(leg:1,matchingEdge:7,fraction:0.5,at:now))
        XCTAssertThrowsError(try p.update(leg:1,matchingEdge:2,fraction:.nan,at:now))
    }
}

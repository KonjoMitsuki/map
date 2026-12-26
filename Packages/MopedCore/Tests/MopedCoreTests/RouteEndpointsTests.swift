import XCTest
@testable import MopedCore

final class RouteEndpointsTests: XCTestCase {
    let a = GeoPoint(0,0), b = GeoPoint(0.01, 0.01)
    func testMissingMatchingAndValidStopsNeverOfferAnUnverifiedRoute() {
        var draft = RouteEndpoints()
        XCTAssertEqual(draft.state,.needsOrigin)
        draft.origin = .init(name:"A", point:a, source:.user)
        XCTAssertEqual(draft.state,.needsDestination)
        draft.destination = .init(name:"B", point:a, source:.apple)
        XCTAssertEqual(draft.state,.sameLocation)
        draft.destination = .init(name:"B", point:b, source:.apple)
        XCTAssertEqual(draft.state,.noMopedProvider)
        draft.changingBackground(to:.apple)
        XCTAssertNotNil(draft.destination)
        draft.changingBackground(to:.blank)
        XCTAssertNil(draft.destination); XCTAssertNotNil(draft.origin)
        XCTAssertNil(RouteEndpoints.Stop(name:"",point:a,source:.user))
        XCTAssertNil(RouteEndpoints.Stop(name:"B",point:GeoPoint(95,0),source:.user))
    }
    func testRejectStaleFutureAndLowAccuracyCurrentLocation() {
        let now = Date(timeIntervalSince1970: 1000)
        func stop(_ delta: Double, _ accuracy: Double) -> RouteEndpoints.Stop? {
            RouteEndpoints.current(Fix(time:now.addingTimeInterval(delta),point:a,accuracy:accuracy),at:now)
        }
        XCTAssertNotNil(stop(-30,50)); XCTAssertNil(stop(-31,5)); XCTAssertNil(stop(1,5)); XCTAssertNil(stop(0,51))
        XCTAssertNil(RouteEndpoints.current(nil,at:now))
    }
}

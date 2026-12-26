import XCTest
@testable import MopedCore
final class NavigationMapGateTests:XCTestCase {
    func testCompatibilityAndUserCanStayOrEndWithoutUsingOldRoute() {
        var g=NavigationMapGate()
        XCTAssertEqual(g.request(.pale),.pale)
        XCTAssertFalse(g.begin(on:.apple,allowed:[]))
        XCTAssertTrue(g.begin(on:.apple,allowed:[.apple]))
        XCTAssertNil(g.request(.blank)); XCTAssertEqual(g.pending,.blank)
        XCTAssertNil(g.resolve(.stay)); XCTAssertEqual(g.state,.guiding(allowed:[.apple]))
        XCTAssertNil(g.request(.standard)); XCTAssertEqual(g.resolve(.endGuidance),.standard); XCTAssertEqual(g.state,.idle)
        XCTAssertNil(g.resolve(.prepareNewRoute))
    }
    func testPreparationIsNotARequestAndUnverifiedReplacementIsNotGuidance() {
        var g=NavigationMapGate()
        XCTAssertTrue(g.begin(on:.standard,allowed:[.pale,.standard]))
        XCTAssertEqual(g.request(.pale),.pale)
        XCTAssertNil(g.request(.apple)); XCTAssertEqual(g.resolve(.prepareNewRoute),.apple)
        XCTAssertEqual(g.state,.requiresNewRoute)
        XCTAssertFalse(g.begin(on:.apple,allowed:[.blank])); XCTAssertEqual(g.state,.requiresNewRoute)
    }
}

import XCTest
import MopedCore

final class ApplePlaceSelectionTests: XCTestCase {
    let a = ApplePlace(name: "合成A", point: GeoPoint(0, 0))
    let b = ApplePlace(name: "合成B", point: GeoPoint(0, 0.01))

    func testM02PreviewCancelReplaceAndClear() {
        var s = ApplePlaceSelection()
        s.show(a, on: .apple)
        XCTAssertNil(s.destination)
        s.confirm(on: .apple)
        XCTAssertEqual(s.destination, a)
        XCTAssertNil(s.preview)
        s.show(b, on: .apple)
        s.show(nil, on: .apple)
        s.confirm(on: .apple)
        XCTAssertEqual(s.destination, a)
        s.show(b, on: .apple)
        s.confirm(on: .apple)
        XCTAssertEqual(s.destination, b)
        s.clear()
        XCTAssertNil(s.destination)
    }

    func testM07CannotSelectOrConfirmAnApplePlaceOnAnotherMap() {
        for background in [BackgroundMap.standard, .pale, .blank] {
            var s = ApplePlaceSelection()
            s.show(a, on: .apple)
            s.confirm(on: .apple)
            s.show(b, on: .apple)
            s.confirm(on: background)
            XCTAssertNil(s.destination)
            XCTAssertNil(s.preview)
            s.show(a, on: background)
            XCTAssertNil(s.preview)
        }
    }
}

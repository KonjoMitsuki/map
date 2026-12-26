import XCTest
@testable import MopedCore
final class DeviationMonitorTests:XCTestCase {
    let shape=[GeoPoint(0,0),GeoPoint(0,0.01)], policy=DeviationMonitor.Policy(meters:40,maxAccuracy:25,consecutive:3,maxGap:5,maxAge:5)!
    func fix(_ t:Double,_ lat:Double=0.001,_ lon:Double=0.005,_ acc:Double=5)->Fix { Fix(time:Date(timeIntervalSince1970:t),point:GeoPoint(lat,lon),accuracy:acc) }
    func sample(_ m:inout DeviationMonitor,_ f:Fix,_ lag:Double=0)->UUID? { m.observe(f, now:f.time.addingTimeInterval(lag)) }
    func testRequiresConsecutiveAccurateFreshObservationsAndStopsOnFailure() throws {
        var m=try XCTUnwrap(DeviationMonitor(shape:shape,policy:policy))
        XCTAssertNil(sample(&m,fix(0)));XCTAssertNil(sample(&m,fix(1)));XCTAssertNil(sample(&m,fix(2,0)))
        XCTAssertNil(sample(&m,fix(3)));XCTAssertNil(sample(&m,fix(3)));XCTAssertNil(sample(&m,fix(4,0.001,0.005,40)))
        XCTAssertNil(sample(&m,fix(5)));XCTAssertNil(sample(&m,fix(6),10));XCTAssertNil(sample(&m,fix(7)))
        XCTAssertNil(sample(&m,fix(20)));XCTAssertNil(sample(&m,fix(21)))
        let id=try XCTUnwrap(sample(&m,fix(22)));XCTAssertNil(sample(&m,fix(23)))
        m.failed(UUID());XCTAssertEqual(m.state,.requesting(id));m.failed(id);XCTAssertEqual(m.state,.unavailable)
        XCTAssertNil(sample(&m,fix(24)))
    }
    func testEndpointVsInfiniteLineAccuracyAndReplacement() throws {
        var m=try XCTUnwrap(DeviationMonitor(shape:shape,policy:policy))
        for t in 0...4 { XCTAssertNil(sample(&m,fix(Double(t),0.00045,0.005,20))) } // ~50 m from segment, uncertain 20 m
        XCTAssertNil(sample(&m,fix(5,0,0.02)));XCTAssertNil(sample(&m,fix(6,0,0.02)))
        let id=try XCTUnwrap(sample(&m,fix(7,0,0.02)))
        XCTAssertFalse(m.acceptReplacement(shape,for:UUID()))
        XCTAssertTrue(m.acceptReplacement([GeoPoint(0,0.01),GeoPoint(0,0.03)],for:id))
        for t in 8...13 { XCTAssertNil(sample(&m,fix(Double(t),0,0.02))) }
        XCTAssertEqual(m.state,.guiding)
    }
    func testDateLineAndInvalidShape() throws {
        var m=try XCTUnwrap(DeviationMonitor(shape:[GeoPoint(0,179.99),GeoPoint(0,-179.99)],policy:policy))
        for t in 0...5 { XCTAssertNil(sample(&m,fix(Double(t),0,180))) }
        XCTAssertNil(DeviationMonitor(shape:[GeoPoint(0,0),GeoPoint(0,2)],policy:policy))
        XCTAssertNil(DeviationMonitor(shape:[GeoPoint(0,0),GeoPoint(0,0)],policy:policy))
        XCTAssertNil(DeviationMonitor.Policy(meters:20,maxAccuracy:20,consecutive:1,maxGap:5,maxAge:5))
    }
}

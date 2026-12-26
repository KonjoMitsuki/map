import XCTest
@testable import MopedCore
final class MopedEligibilityTests:XCTestCase {
    typealias E=MopedEligibility
    func date(_ stamp:String)->Date { ISO8601DateFormatter().date(from:stamp)! }
    let fri=ISO8601DateFormatter().date(from:"2026-12-25T22:00:00+09:00")!
    var proof:E.Evidence { E.Evidence(revision:"synthetic-1",validFrom:fri.addingTimeInterval(-86400),validUntil:fri.addingTimeInterval(2*86400))! }
    func testVehicleRoadUserAndUnknownAreSeparate() {
        func verdict(_ kind:E.RoadKind,_ rule:E.Rule,_ blocked:Bool=false)->E.Verdict {
            E.evaluate(road:kind,rule:rule,evidence:proof,userExcluded:blocked,from:fri,through:fri)
        }
        XCTAssertEqual(verdict(.expressway,.verifiedAllowed),.roadClassProhibited)
        XCTAssertEqual(verdict(.motorVehiclesOnly,.verifiedAllowed),.roadClassProhibited)
        XCTAssertEqual(verdict(.ordinary,.prohibited),.vehicleProhibited)
        XCTAssertEqual(verdict(.ordinary,.verifiedAllowed,true),.userExcluded)
        XCTAssertEqual(verdict(.unknown,.verifiedAllowed),.unverified)
        XCTAssertEqual(verdict(.ordinary,.unknown),.unverified)
        XCTAssertEqual(E.evaluate(road:.ordinary,rule:.verifiedAllowed,evidence:nil,userExcluded:false,from:fri,through:fri),.unverified)
        XCTAssertEqual(E.evaluate(road:.ordinary,rule:.verifiedAllowed,evidence:proof,userExcluded:false,from:fri,through:fri.addingTimeInterval(2*86400)),.unverified)
    }
    func testJSTFridayNightThroughSaturdayAndIntervalBoundaries() throws {
        let rule=E.Rule.prohibitedDuring(try XCTUnwrap(E.WeeklyWindow(isoWeekdays:[5],start:22*60,end:2*60)))
        func v(_ a:String,_ b:String)->E.Verdict { E.evaluate(road:.ordinary,rule:rule,evidence:proof,userExcluded:false,from:date(a),through:date(b)) }
        XCTAssertEqual(v("2026-12-25T21:50:00+09:00","2026-12-25T22:00:00+09:00"),.conditionalProhibition)
        XCTAssertEqual(v("2026-12-26T01:59:00+09:00","2026-12-26T02:00:00+09:00"),.conditionalProhibition)
        XCTAssertEqual(v("2026-12-26T02:00:00+09:00","2026-12-26T02:05:00+09:00"),.allowed)
        XCTAssertEqual(v("2026-12-26T22:00:00+09:00","2026-12-26T22:05:00+09:00"),.allowed)
        XCTAssertNil(E.WeeklyWindow(isoWeekdays:[0],start:0,end:60));XCTAssertNil(E.WeeklyWindow(isoWeekdays:[1],start:0,end:0))
    }
    func testIntegratedRestrictionsAndForecastHorizon() throws {
        let segments:[E.Segment]=[
            .init(id:1,from:0,to:2,meters:5,seconds:1,road:.expressway,rule:.verifiedAllowed,evidence:proof),
            .init(id:2,from:0,to:2,meters:7,seconds:1,road:.ordinary,rule:.unknown,evidence:proof),
            .init(id:3,from:0,to:1,meters:20,seconds:15,road:.ordinary,rule:.verifiedAllowed,evidence:proof),
            .init(id:4,from:1,to:2,meters:20,seconds:15,road:.ordinary,rule:.verifiedAllowed,evidence:proof)]
        func run(_ a:Int,_ b:Int,_ seconds:Double,_ excluded:Set<Int>=[]) throws ->E.SearchResult {
            try E.search(nodes:[0,1,2],segments:segments,origin:a,destination:b,start:fri,through:fri.addingTimeInterval(seconds),userExcluded:excluded)
        }
        let r=try run(0,2,60)
        XCTAssertEqual(r.candidate?.edgeIDs,[3,4]);XCTAssertEqual(r.excludedByEdge,[1:.roadClassProhibited,2:.unverified])
        XCTAssertNil(try run(2,0,60).candidate);XCTAssertNil(try run(0,2,60,[3]).candidate)
        XCTAssertTrue(try run(0,2,25).exceedsCheckedHorizon)
    }
}

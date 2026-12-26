import Foundation
import XCTest
@testable import MopedCore
final class LocalCourseTests:XCTestCase {
    let pack=LocalRoadPack.demonstration, t=Date(timeIntervalSince1970:1780000000)
    func testN02FastIllegalRoadsExcludedAndOnlyExplicitTurnsUsed() throws {
        let c=try LocalCourse.make(pack:pack,from:1,to:4,at:t)
        XCTAssertEqual(c.edges.map(\.id),[10,11,12]);XCTAssertEqual(c.legs.map(\.next),[.left,.right,.arrive])
        XCTAssertEqual(try LocalCourse.make(pack:pack,from:1,to:4,at:t,excluded:[11]).edges.map(\.id),[10,20,21])
        XCTAssertThrowsError(try LocalCourse.make(pack:pack,from:4,to:1,at:t))
        var d=try dictionary()
        for move in ["unsupported","prohibited"] {
            d["turns"]=[["incoming":10,"outgoing":11,"move":move]]
            let limited=try decode(d)
            XCTAssertThrowsError(try LocalCourse.make(pack:limited,from:1,to:4,at:t))
        }
    }
    func dictionary() throws->[String:Any] {
        let enc=JSONEncoder();enc.dateEncodingStrategy = .iso8601
        return try XCTUnwrap(JSONSerialization.jsonObject(with:enc.encode(pack)) as? [String:Any])
    }
    func decode(_ obj:[String:Any])throws ->LocalRoadPack {try .decode(JSONSerialization.data(withJSONObject:obj))}
    func testManifestCannotGrantItselfTrustAndExpiryIsChecked() throws {
        let copy=try decode(dictionary())
        XCTAssertEqual(copy.availability(origin:.file,vettedDigest:true,at:t),.unverifiedFile)
        var d=try dictionary();d["synthetic"]=false
        let real=try decode(d)
        XCTAssertEqual(real.availability(origin:.file,vettedDigest:false,at:t),.unverifiedFile)
        XCTAssertEqual(real.availability(origin:.file,vettedDigest:true,at:.distantFuture),.expired)
        XCTAssertThrowsError(try LocalCourse.make(pack:real,from:1,to:4,at:.distantFuture))
        d["turns"]=[["incoming":11,"outgoing":10,"move":"right"]]
        XCTAssertThrowsError(try decode(d))
    }
    func testMatchDistinguishesMidRoadProgressFromIntersectionEndpoints() throws {
        let c=try LocalCourse.make(pack:pack,from:1,to:4,at:t),p=GeoPoint(0,0.0005)
        XCTAssertEqual(LocalCourse.node(near:c.shape[0],in:pack,accuracy:4),1)
        XCTAssertNil(LocalCourse.node(near:p,in:pack,accuracy:4))
        let hit=try XCTUnwrap(RoadMatch.project(p,from:c.shape[0],to:c.shape[1],id:10))
        XCTAssertEqual(hit.fraction,0.5,accuracy:0.0001); XCTAssertEqual(hit.offsetMeters,0,accuracy:0.01)
        XCTAssertEqual(RoadMatch.along(p,segments:[(10,c.shape[0],c.shape[1]),(11,GeoPoint(0.00001,0),GeoPoint(0.00001,0.001))],radius:10,ambiguity:3),.ambiguous)
    }
}

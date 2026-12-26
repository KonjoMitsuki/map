import XCTest
@testable import MopedCore
final class UserRoadExclusionsTests:XCTestCase {
    typealias X=UserRoadExclusions
    func mark(_ kind:Mark.Kind,_ direction:Mark.Direction = .both,_ condition:String="") -> Mark {
        var m=Mark(points:[GeoPoint(0,0),GeoPoint(0.01,0)],title:"架空の区間");m.kind=kind
        var r=Mark.Restriction();r.direction=direction;r.condition=condition;m.restriction=r;return m
    }
    func testManualBindingOnlyForRequestedDirectionAndRevision() {
        var m=mark(.prohibited,.drawn)
        let b=X.Binding(mark:m,revision:"sample1",forward:[1],reverse:[2])
        func result(_ rev:String="sample1",_ edges:Set<Int>=[1,2])->X.Result {
            X.resolve([m],bindings:[b],graphRevision:rev,knownEdges:edges)
        }
        XCTAssertEqual(result().blockedEdges,[1])
        m.restriction?.direction = .reverse;XCTAssertEqual(result().blockedEdges,[2])
        m.restriction?.direction = .both;XCTAssertEqual(result().blockedEdges,[1,2])
        XCTAssertEqual(result("sample2").unresolved[m.id],.staleOrInvalidBinding)
        XCTAssertEqual(result("sample1",[9]).unresolved[m.id],.staleOrInvalidBinding)
        m.kind = .caution;XCTAssertTrue(result().blockedEdges.isEmpty);XCTAssertTrue(result().unresolved.isEmpty)
    }
    func testUnmatchedAndConditionalUserMarkNeverSilentlyIgnored() throws {
        let m=mark(.prohibited), conditional=mark(.prohibited,.both,"休日の朝")
        let t=Date(timeIntervalSince1970:0)
        let plan=try X.plan(marks:[m,conditional],bindings:[],graphRevision:"sample",nodes:[0,1],segments:[],origin:0,destination:1,start:t,through:t)
        guard case .review(let warnings)=plan else { return XCTFail("要確認の回避指定を残したまま候補を返した") }
        XCTAssertEqual(warnings[m.id],.needsRoadMatch);XCTAssertEqual(warnings[conditional.id],.needsConditionReview)
    }
}

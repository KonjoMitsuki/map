import XCTest
import MopedCore

final class TileRecoveryTests: XCTestCase {
    func testM07StaleFailureCannotUndoRetryOrReturnFromBlankMap() {
        var state = TileRecovery()
        let first = state.generation
        state.reportFailure(from: first)
        XCTAssertTrue(state.failed)
        state.reset()
        let retry = state.generation
        XCTAssertNotEqual(first, retry)
        state.reportFailure(from: first)
        XCTAssertFalse(state.failed)
        state.reportFailure(from: retry)
        XCTAssertTrue(state.failed)
        state.reset()
        state.reset()
        state.reportFailure(from: retry)
        XCTAssertFalse(state.failed)
    }
}

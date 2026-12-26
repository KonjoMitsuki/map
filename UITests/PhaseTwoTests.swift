import XCTest

final class PhaseTwoTests: XCTestCase {
    func testE04ClassifyFinishedTripAndRestoreLayerFilter() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let start = app.buttons["記録開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        let finish = app.buttons["終了"]
        XCTAssertTrue(finish.waitForExistence(timeout: 15))
        finish.tap()
        app.buttons["終了して履歴に保存"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        let history = app.buttons["走行履歴・メモ・バックアップ"]
        history.tap()
        let latest = app.descendants(matching: .any)["history.trip"].firstMatch
        XCTAssertTrue(latest.waitForExistence(timeout: 10))
        latest.tap()
        XCTAssertTrue(app.navigationBars["走行の詳細"].waitForExistence(timeout: 10))
        let menu = app.buttons["trip.travelMode"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["自転車"].tap()
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "自転車"), object: menu)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 10), .completed)
        app.navigationBars["走行の詳細"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["記録とメモ"].waitForExistence(timeout: 10))
        app.buttons["閉じる"].tap()

        let layers = app.buttons["map.layers"]
        layers.tap()
        func revealFilter() -> XCUIElement {
            let picker = app.buttons["layers.travelMode"]
            for _ in 0..<4 {
                if picker.exists && picker.isHittable { break }
                app.swipeUp()
            }
            return picker
        }
        let filter = revealFilter()
        XCTAssertTrue(filter.isHittable)
        filter.tap()
        app.buttons["自転車"].tap()
        app.buttons["完了"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(layers.waitForExistence(timeout: 25))
        layers.tap()
        let restored = revealFilter()
        XCTAssertTrue(restored.isHittable)
        XCTAssertEqual(restored.value as? String, "自転車")
    }
}

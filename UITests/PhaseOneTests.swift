import XCTest

/// 外部地図や実際の位置を必要としない、ユーザーの操作経路の受入試験。
final class PhaseOneTests: XCTestCase {
    func testM03M06ManualPanRestoresPinScreenPositionAfterRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let layers = app.buttons["map.layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 25))
        layers.tap()
        app.buttons["background.blank"].tap()
        app.buttons["完了"].tap()
        app.buttons["地図に書き込む"].tap()
        app.buttons["ピンを追加"].tap()
        app.buttons["ここにピンを置く"].tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("test-anchor")
        app.buttons["保存"].tap()
        let pin = app.buttons["メモ・test-anchor"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 12))
        let initial = pin.frame.midX
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.38))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.38))
        from.press(forDuration: 0.2, thenDragTo: to)
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(pin.frame.midX - initial) > 15
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 8), .completed)
        let before = pin.frame
        app.terminate()
        app.launch()
        XCTAssertTrue(pin.waitForExistence(timeout: 20))
        XCTAssertEqual(pin.frame.midX, before.midX, accuracy: 4)
        XCTAssertEqual(pin.frame.midY, before.midY, accuracy: 4)
    }

    func testA02HighlightSurvivesMapSwitchAndRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let layers = app.buttons["map.layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 25))
        layers.tap()
        app.buttons["background.blank"].tap()
        app.buttons["完了"].tap()

        app.buttons["地図に書き込む"].tap()
        app.buttons["マーカーを描く"].tap()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.42))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.53))
        from.press(forDuration: 0.2, thenDragTo: to)
        let save = app.buttons["マーカーを保存"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.navigationBars["マーカー"].waitForExistence(timeout: 8))
        app.buttons["保存"].tap()
        XCTAssertTrue(layers.waitForExistence(timeout: 5))
        layers.tap()
        app.buttons["background.apple"].tap()
        app.buttons["完了"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(layers.waitForExistence(timeout: 20))
        XCTAssertTrue(layers.label.contains("Appleマップ"))
        app.buttons["走行履歴・メモ・バックアップ"].tap()
        let saved = app.buttons["マーカー"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        saved.tap()
        XCTAssertTrue(app.navigationBars["マーカー"].waitForExistence(timeout: 10))
    }
}

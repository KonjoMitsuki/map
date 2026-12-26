import XCTest

/// シミュレータの公開UIだけを操作する。iPhoneのロックや再署名の代用にはしない。
final class PhaseZeroTests: XCTestCase {
    private func app() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        return app
    }

    func testE01E02S01RecordPauseFinishAndRelaunch() {
        let app = app()
        let start = app.buttons["記録開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        XCTAssertTrue(app.buttons["一時停止"].waitForExistence(timeout: 15))
        app.buttons["一時停止"].tap()
        XCTAssertTrue(app.buttons["再開"].waitForExistence(timeout: 10))
        app.buttons["再開"].tap()
        XCTAssertTrue(app.buttons["一時停止"].waitForExistence(timeout: 10))
        app.buttons["終了"].tap()
        app.buttons["終了して履歴に保存"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        let history = app.buttons["走行履歴・メモ・バックアップ"]
        XCTAssertTrue(history.waitForExistence(timeout: 20))
        history.tap()
        XCTAssertTrue(app.navigationBars["記録とメモ"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["終了した記録はここに表示されます。"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["history.trip"].firstMatch.waitForExistence(timeout: 10))
    }

    func testE02RelaunchAfterForceTerminationShowsInterruption() {
        let app = app()
        let start = app.buttons["記録開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 25))
        start.tap()
        XCTAssertTrue(app.buttons["一時停止"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "前回の記録は途中で中断")).firstMatch.waitForExistence(timeout: 10))
    }

    func testM03M06OpenBlankMapAndRelaunch() {
        let app = app()
        let layers = app.buttons["map.layers"]
        XCTAssertTrue(layers.waitForExistence(timeout: 25))
        layers.tap()
        let blank = app.buttons["background.blank"]
        XCTAssertTrue(blank.waitForExistence(timeout: 10))
        blank.tap()
        app.buttons["完了"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(layers.waitForExistence(timeout: 20))
        XCTAssertTrue(layers.label.contains("開拓白地図"))
        XCTAssertFalse(app.buttons["地点を検索"].exists)
    }
}

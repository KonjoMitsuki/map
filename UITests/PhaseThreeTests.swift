import XCTest

final class PhaseThreeTests: XCTestCase {
    func testN01DraftNeverDisplaysAnUnverifiedMopedRouteOrStopsRecording() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(ja)", "-AppleLocale","ja_JP"]
        app.launch()
        let editor = app.buttons["経路の地点"]
        XCTAssertTrue(editor.waitForExistence(timeout: 25))
        editor.tap()
        XCTAssertTrue(app.staticTexts["出発地を選んでください。"].waitForExistence(timeout: 10))
        app.buttons["地図の中心を出発地にする"].tap()
        XCTAssertTrue(app.staticTexts["目的地を選んでください。"].exists)
        app.buttons["地図の中心を目的地にする"].tap()
        XCTAssertTrue(app.staticTexts["出発地と目的地が同じです。"].exists)
        app.buttons["閉じる"].tap()
        app.buttons["記録開始"].tap()
        XCTAssertTrue(app.buttons["終了"].waitForExistence(timeout: 10))
        editor.tap()
        app.buttons["両方の地点を解除"].tap()
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["終了"].exists)
        app.buttons["終了"].tap()
        app.buttons["終了して履歴に保存"].tap()
        XCTAssertTrue(app.buttons["記録開始"].waitForExistence(timeout: 10))
    }
}

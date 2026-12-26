import XCTest
final class NavigationPracticeTests:XCTestCase {
    func testPracticeGuidanceActuallyReplansAndStopsWithoutRecording() {
        let app=XCUIApplication();app.launchArguments=["-AppleLanguages","(ja)","-AppleLocale","ja_JP"];app.launch()
        let editor=app.buttons["経路の地点"];XCTAssertTrue(editor.waitForExistence(timeout:25));editor.tap()
        app.buttons["端末内ナビ"].tap()
        let start=app.buttons["架空コースで案内を試す"];XCTAssertTrue(start.waitForExistence(timeout:10));start.tap()
        XCTAssertTrue(app.staticTexts["次の交差点を左折"].waitForExistence(timeout:10))
        app.buttons["次の地点へ進む"].tap()
        app.buttons["別の道に逸れる"].tap()
        XCTAssertTrue(app.staticTexts["逸脱を確認し、経路を再探索しました。"].exists)
        app.buttons["次の地点へ進む"].tap();app.buttons["次の地点へ進む"].tap()
        XCTAssertTrue(app.staticTexts["目的地に到着しました。"].exists)
        app.buttons["案内を終了"].tap()
        XCTAssertTrue(start.waitForExistence(timeout:10))
    }
}

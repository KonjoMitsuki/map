import XCTest
import UIKit

/// 外部地図や実際の位置を必要としない、ユーザーの操作経路の受入試験。
final class PhaseOneTests: XCTestCase {
    func testM03M06ManualPanRestoresPinScreenPositionAfterRelaunch() throws {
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
        // SwiftUIのposition外枠ではなく、実際に描画されたピンの色を測る。
        let initialAX = pin.frame.midX
        let initial = try renderedBluePin(in: app)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.40))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.46, dy: 0.40))
        from.press(forDuration: 0.2, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        let before = try renderedBluePin(in: app)
        print("テストピンの移動量 (pt): rendered=\(before.x-initial.x), accessibility=\(pin.frame.midX-initialAX)")
        XCTAssertGreaterThan(before.x-initial.x, 15, "目に見えるピンが動くこと")
        app.terminate()
        app.launch()
        XCTAssertTrue(pin.waitForExistence(timeout: 20))
        let after = try renderedBluePin(in: app)
        XCTAssertEqual(after.x, before.x, accuracy: 4)
        XCTAssertEqual(after.y, before.y, accuracy: 4)
    }

    /// 白地図中央の青いピンだけを抽出。画面画像を添付・外部保存しない。
    private func renderedBluePin(in app: XCUIApplication) throws -> CGPoint {
        let screenshot = app.screenshot().image
        let source = try XCTUnwrap(screenshot.cgImage)
        let width = Int(app.frame.width.rounded()), height = Int(app.frame.height.rounded())
        var data = [UInt8](repeating: 0, count: width * height * 4)
        return try data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) -> CGPoint in
            let ctx = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            var sumX = 0, sumY = 0, count = 0
            for y in (height * 28 / 100)..<(height * 70 / 100) {
                for x in (width / 8)..<(width * 7 / 8) {
                    let i = 4 * (y*width+x)
                    let r = Int(bytes[i]), g = Int(bytes[i+1]), b = Int(bytes[i+2])
                    if b-r > 65 && b-g > 30 && g > 35 {
                        sumX += x; sumY += y; count += 1
                    }
                }
            }
            XCTAssertGreaterThan(count, 20, "白地図にテスト用の青いピンが描画されること")
            return CGPoint(x: Double(sumX)/Double(max(count,1)), y: Double(sumY)/Double(max(count,1)))
        }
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

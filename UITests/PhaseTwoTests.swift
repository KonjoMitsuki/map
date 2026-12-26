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
        // 出し入れされるmenuのAX valueに依存せず、利用者が次回見る履歴を検査。
        app.terminate()
        app.launch()
        XCTAssertTrue(history.waitForExistence(timeout: 25))
        history.tap()
        let labelled = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "history.trip", "自転車")).firstMatch
        XCTAssertTrue(labelled.waitForExistence(timeout: 12), "再起動した履歴に手動分類を表示すること")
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
        XCTAssertTrue((restored.value as? String) == "自転車" || restored.label.contains("自転車"), "復元したフィルターを画面から確認できること")
        app.terminate()
    }
    /// クリーンなCIシミュレータのみ。このiPhone内へ保存し、同じファイルを選び直す。
    func testS02FilesExportAndReimportSameBackup() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        let history = app.buttons["走行履歴・メモ・バックアップ"]
        let start = app.buttons["記録開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        let finish = app.buttons["終了"]
        XCTAssertTrue(finish.waitForExistence(timeout: 15))
        finish.tap()
        app.buttons["終了して履歴に保存"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        XCTAssertTrue(history.waitForExistence(timeout: 30))
        history.tap()
        XCTAssertTrue(app.descendants(matching: .any)["history.trip"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["バックアップと復元"].tap()
        app.buttons["JSONを書き出す"].tap()

        // 一部のOSではファイル選択が別プロセス、または初回案内・共有シート経由で表示される。
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        let roots = [app, system, files]
        func find(_ names: [String], buttonsOnly: Bool) -> XCUIElement {
            let pred = NSPredicate(format: "label IN %@ OR identifier IN %@", names, names)
            let queries = roots.map { buttonsOnly ? $0.buttons.matching(pred) : $0.descendants(matching: .any).matching(pred) }
            for q in queries {
                let first = q.firstMatch
                if first.exists && first.isHittable { return first }
            }
            return queries[0].firstMatch
        }
        func button(_ names: [String]) -> XCUIElement { find(names, buttonsOnly: true) }
        func named(_ names: [String]) -> XCUIElement { find(names, buttonsOnly: false) }
        func diagnose(_ label: String) {
            // 新規シミュレータ限定。ファイル名・画像・本文は出さず、画面種別とボタン名だけを記録。
            let safe = ["Save","Done","Cancel","Continue","Browse","Save to Files","Open","保存","完了","キャンセル","続ける","ブラウズ","ファイルに保存","開く"]
            for (n,root) in roots.enumerated() {
                let btns = root.buttons.matching(NSPredicate(format:"label IN %@",safe)).allElementsBoundByIndex.map(\.label)
                let dialogs = root.descendants(matching:.any).matching(NSPredicate(format:"label IN %@",["On My iPhone","このiPhone内","Downloads","ダウンロード","Locations","場所","Recents","最近使った項目","書き出せません。記録の終了とデータの容量を確認してください。"])).allElementsBoundByIndex.map(\.label)
                print("S02 \(label) host[\(n)] buttons=\(btns), surfaces=\(dialogs)")
            }
        }
        let locations = ["このiPhone内", "On My iPhone"]
        var save = button(["保存", "Save", "Done", "完了"])
        if !save.exists {
            let intro = button(["続ける", "Continue"])
            if intro.exists && intro.isHittable { intro.tap() }
            let action = named(["ファイルに保存","Save to Files"])
            if action.exists && action.isHittable { action.tap() }
            save = button(["保存","Save","Done","完了"])
        }
        if !save.waitForExistence(timeout: 12) { diagnose("保存先表示"); XCTFail("端末内保存ダイアログに到達できなかった"); return }
        let localBar = app.navigationBars.matching(NSPredicate(format: "identifier IN %@ OR label IN %@", locations, locations)).firstMatch
        if !localBar.exists {
            let local = named(locations)
            if !local.exists || !local.isHittable {
                let browse = button(["ブラウズ", "Browse", "戻る", "Back"])
                if browse.exists && browse.isHittable { browse.tap() }
            }
            XCTAssertTrue(local.waitForExistence(timeout: 8), "端末内の保存先を確認できないので他へは保存しない")
            local.tap()
        }
        XCTAssertTrue(save.isHittable)
        save.tap()
        let success = app.staticTexts["書き出しました。"]
        guard success.waitForExistence(timeout: 60) else {
            diagnose("保存を押した後")
            XCTFail("ファイルの保存完了が通知されなかった")
            return
        }
        guard let exportedName = success.value as? String, exportedName.hasPrefix("MopedMap-backup-") else {
            XCTFail("今回書き出したファイル名を確認できない")
            return
        }
        let stem = (exportedName as NSString).deletingPathExtension
        app.buttons["JSONから復元する"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", stem)).firstMatch
        if !file.waitForExistence(timeout: 6) {
            let local = named(locations)
            if !local.exists || !local.isHittable {
                let browse = named(["ブラウズ", "Browse"])
                if browse.exists && browse.isHittable { browse.tap() }
            }
            if local.exists && local.isHittable { local.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        file.tap()
        let confirm = app.buttons["復元する"]
        if !confirm.waitForExistence(timeout: 3) {
            let open = button(["開く", "Open"])
            if open.exists && open.isHittable { open.tap() }
        }
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["0件を追加しました。"].waitForExistence(timeout: 12))
    }

}

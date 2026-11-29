import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ flags: [String] = [], language: String = "zh-Hans", reset: Bool = true,
                        paste: String? = nil, file: String? = nil, skipWelcome: Bool = true,
                        expectPaywall: Bool = false) {
        let locales = ["en": "en_US", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "ja": "ja_JP"]
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", locales[language] ?? "en_US"] + (reset ? ["-reset"] : [])
            + (skipWelcome ? ["-skip-welcome-paywall"] : []) + flags
        app.launchEnvironment = [:]
        if let paste { app.launchEnvironment["TAPECALC_PASTE"] = paste }
        if let file { app.launchEnvironment["TAPECALC_IMPORT"] = file }
        app.launch()
        if expectPaywall || flags.contains("-paywall") {
            XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 12))
        } else {
            XCTAssertTrue(app.buttons["home.tapes"].waitForExistence(timeout: 12))
        }
    }

    private func tap(_ identifier: String) {
        let predicate = NSPredicate(format: "identifier == %@", identifier)
        let candidates = app.buttons.matching(predicate)
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 6), identifier)
        let button = candidates.allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(button, identifier)
        button?.tap()
    }

    private func menu(_ label: String, identifier: String) {
        let candidates = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", identifier, label))
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 6), label)
        let button = candidates.allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(button, label)
        button?.tap()
    }

    private func total(_ amount: String) {
        let total = app.staticTexts["home.total"]
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label == %@", amount),
                                                 object: total)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 15), .completed, "Expected \(amount)")
    }

    private func keys(_ keys: String) {
        for key in keys { tap("key." + String(key)) }
    }

    private func correctAmount(index: Int, delete: Int, with value: String, finish: Bool = true) {
        let amount = app.textFields["row.amount.\(index)"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        for _ in 0..<delete { tap("key.delete") }
        keys(value)
        if finish { tap("key.done") }
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFirstAmountNegativeAndReopen() {
        launch()
        total("0.00")
        correctAmount(index: 0, delete: 0, with: "-1.25")
        total("-1.25")
        app.terminate()
        launch(reset: false)
        total("-1.25")
    }

    func testPasteCorrectCopyShareAndUndo() {
        launch(paste: "高铁 128\n午饭 65\n打车 32.5.0\n退款 -10")
        tap("home.paste")
        total("183.00")
        XCTAssertTrue(app.staticTexts["home.count"].label.contains("待核对"))
        XCTAssertFalse(app.buttons["home.copy"].isEnabled)
        XCTAssertFalse(app.buttons["home.share"].isEnabled)
        tap("home.undo")
        total("0.00")
        tap("home.paste")
        correctAmount(index: 2, delete: 6, with: "32.50")
        total("215.50")
        tap("home.copy")
        XCTAssertEqual(app.staticTexts["home.notice"].label, "已复制")
        tap("home.share")
        let marker = app.staticTexts["share.requested"]
        XCTAssertTrue(marker.waitForExistence(timeout: 8))
        XCTAssertEqual(marker.label, "分享明细图")
    }

    func testLongShareUsesTextAndPublicCardDoesNotLeaveApp() {
        launch(["-premium-user"], paste: Array(repeating: "1", count: 13).joined(separator: "\n"))
        tap("home.paste")
        total("13.00")
        tap("home.share")
        let marker = app.staticTexts["share.requested"]
        XCTAssertTrue(marker.waitForExistence(timeout: 8))
        XCTAssertEqual(marker.label, "完整明细文本已准备")
        tap("home.more")
        menu("分享核对卡（隐藏金额）", identifier: "more.public")
        let imageMarker = app.staticTexts.matching(identifier: "share.requested")
            .matching(NSPredicate(format: "label == %@", "分享明细图")).firstMatch
        XCTAssertTrue(imageMarker.waitForExistence(timeout: 15),
                      "Public card was not prepared.\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["home.more"].isHittable)
    }

    func testFreeCanImportAndEditExistingTape() {
        launch(["-premium-user"])
        tap("home.tapes")
        tap("tape.meal")
        correctAmount(index: 0, delete: 0, with: "5")
        total("5.00")
        app.terminate()
        let file = #"{"version":1,"lines":[{"amount":"12.5","note":"Taxi 21"}]}"#
        launch(["-import-fixture"], reset: false, file: file)
        total("17.50")
        XCTAssertEqual(app.staticTexts["home.notice"].label, "已导入 1 项")
        tap("home.undo")
        total("5.00")
        tap("home.tapes")
        tap("tape.new")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["paywall.status"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap("paywall.done")
        tap("panel.done")
        correctAmount(index: 0, delete: 1, with: "6")
        total("6.00")
    }

    func testFreshInstallShowsWelcomeOnceAndLegacyOrPurchasedUsersSkipIt() {
        launch(skipWelcome: false, expectPaywall: true)
        XCTAssertFalse(app.buttons["home.tapes"].exists)
        XCTAssertTrue(app.buttons["paywall.done"].isHittable)
        tap("paywall.continueFree")
        total("0.00")
        app.terminate()
        launch(reset: false, skipWelcome: false)
        XCTAssertFalse(app.staticTexts["paywall.title"].exists)
        app.terminate()
        launch(["-legacy-user"], skipWelcome: false)
        XCTAssertFalse(app.staticTexts["paywall.title"].exists)
        app.terminate()
        launch(["-premium-user"], skipWelcome: false)
        XCTAssertFalse(app.staticTexts["paywall.title"].exists)
    }

    func testFreeSixthEntryOpensUpgradeAndLeavesTotalsAlone() {
        launch(paste: "1\n1\n1\n1\n1")
        tap("home.paste")
        total("5.00")
        tap("home.add")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap("paywall.done")
        total("5.00")
        correctAmount(index: 0, delete: 1, with: "2")
        total("6.00")
    }

    func testFreeCanEditAnExistingTapeOverTheLimit() {
        launch(["-premium-user"], paste: "1\n1\n1\n1\n1\n1")
        tap("home.paste")
        total("6.00")
        app.terminate()
        launch(reset: false)
        total("6.00")
        correctAmount(index: 0, delete: 1, with: "3")
        total("8.00")
        tap("home.add")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
    }

    func testSecondPinnedTapeShowsUpgrade() {
        launch(["-premium-user"])
        tap("home.tapes")
        tap("tape.new")
        app.terminate()
        launch(reset: false)
        tap("home.tapes")
        app.buttons["tape.select.0"].swipeLeft()
        tap("tape.pin.0")
        app.buttons["tape.select.1"].swipeLeft()
        tap("tape.pin.1")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testCSVAndEditableFileEachHaveOneConfirmedUse() {
        launch(paste: "1")
        tap("home.paste")
        func openExport(_ label: String, identifier: String) {
            tap("home.more")
            menu("导出文件", identifier: "more.export")
            menu(label, identifier: identifier)
        }
        func confirmExport() {
            answerPremiumSample("体验这项功能")
            let feedback = app.staticTexts["share.requested"]
            XCTAssertTrue(feedback.waitForExistence(timeout: 8))
            XCTAssertEqual(feedback.label, "文件已准备")
        }
        openExport("CSV 表格", identifier: "export.csv")
        answerPremiumSample("取消")
        XCTAssertFalse(app.staticTexts["share.requested"].exists)
        openExport("CSV 表格", identifier: "export.csv")
        confirmExport()
        openExport("CSV 表格", identifier: "export.csv")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
        tap("paywall.done")
        openExport("可编辑纸带（.sumtape）", identifier: "export.sumtape")
        confirmExport()
        app.terminate()
        launch(reset: false)
        openExport("CSV 表格", identifier: "export.csv")
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
    }

    func testThemeSampleUsesOneAlertAboveSettingsPanel() {
        launch()
        tap("home.more")
        menu("设置", identifier: "more.settings")
        tap("settings.theme")
        tap("theme.green")
        answerPremiumSample("取消")
        tap("theme.green")
        answerPremiumSample("体验这项功能")
        XCTAssertTrue(app.buttons["theme.green"].firstMatch.waitForNonExistence(timeout: 6))
    }

    private func answerPremiumSample(_ button: String) {
        let prompt = app.alerts.matching(identifier: "高级功能可免费体验 1 次").firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(app.alerts.count, 1)
        prompt.buttons.matching(identifier: button).firstMatch.tap()
        XCTAssertTrue(prompt.waitForNonExistence(timeout: 6))
    }

    func testNextAmountAndRename() {
        launch()
        correctAmount(index: 0, delete: 0, with: "1", finish: false)
        tap("key.next")
        keys("2")
        tap("key.done")
        total("3.00")
        tap("home.more")
        menu("重命名纸带", identifier: "more.rename")
        let alert = app.alerts.firstMatch
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let previous = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        field.typeText("Travel")
        alert.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["home.tapes"].label.contains("Travel"))
    }

    func testClearUsesSystemConfirmationAndUndo() {
        launch(paste: "1\n2")
        tap("home.paste")
        total("3.00")
        tap("home.more")
        menu("清空纸带", identifier: "more.clear")
        let clear = app.alerts.buttons["清空纸带"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        total("0.00")
        tap("home.undo")
        total("3.00")
    }

    func testStoreEnglish() { storeShots("en") }
    func testStoreSimplifiedChinese() { storeShots("zh-Hans") }
    func testStoreTraditionalChinese() { storeShots("zh-Hant") }
    func testStoreJapanese() { storeShots("ja") }

    private func storeShots(_ language: String) {
        launch(["-store-demo"], language: language)
        total("215.50")
        shot("store-\(language)-01-paste")

        correctAmount(index: 2, delete: 5, with: "42.50")
        total("225.50")
        shot("store-\(language)-02-edit")

        launch(["-store-demo", "-invalid-demo"], language: language)
        total("183.00")
        app.textFields["row.amount.2"].tap()
        XCTAssertTrue(app.buttons["key.done"].waitForExistence(timeout: 5))
        shot("store-\(language)-03-review")

        launch(["-store-demo"], language: language)
        tap("home.share")
        XCTAssertTrue(app.staticTexts["share.requested"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["preview.done"].exists)
        shot("store-\(language)-04-share")

        launch(["-store-demo", "-notes-demo"], language: language)
        total("215.50")
        shot("store-\(language)-05-notes")
    }

    func testPaidScreenshot() {
        launch(["-paywall"])
        XCTAssertTrue(app.staticTexts["paywall.title"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["paywall.title"].label, "解锁高级版")
        XCTAssertTrue(app.buttons["paywall.buy"].label.contains("US$2.99"))
        XCTAssertTrue(app.buttons["paywall.restore"].exists)
        shot("paid-01-paywall")
    }
}

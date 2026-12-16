import XCTest

/// App Store 掲載用スクリーンショットを撮る。手順は docs/SCREENSHOTS.md。
///
/// 画面の切り替わりに合わせて撮るため、XCUIScreen で撮って xcresult の添付として持ち帰る。
/// Xcode で Cmd+U を押しても走らないよう、撮影専用の LiftraScreenshots スキームにだけ入れている。
final class ScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureAll() throws {
        let app = launch(scenario: "history")
        try captureMuscleMap(app)

        tapTab(app, index: TabIndex.menu)
        capture(named: "02-split")

        tapTab(app, index: TabIndex.history)
        capture(named: "04-history")

        tapTab(app, index: TabIndex.analytics)
        capture(named: "05-analytics")

        // 実施中のトレーニングがあると、起動時に記録画面が開く。
        _ = launch(scenario: "activeWorkout")
        capture(named: "03-workout")

        try captureSiriShortcuts()
    }

    /// ホームの筋肉マップ。デモの履歴は1部位あたり週6〜9セットなので、既定の週10セットだと
    /// 目安以上の部位が1つも出ない。目安を週6セットに下げて濃淡がそろうようにする。
    @MainActor
    private func captureMuscleMap(_ app: XCUIApplication) throws {
        let targetMenu = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["目安 週10セット", "Target: 10 sets a week"])
        ).firstMatch
        XCTAssertTrue(targetMenu.waitForExistence(timeout: 5), "筋肉マップの目安メニューが見つからない")
        targetMenu.tap()

        let sixSets = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["週6セット", "6 sets a week"])
        ).firstMatch
        XCTAssertTrue(sixSets.waitForExistence(timeout: 3), "目安の選択肢が見つからない")
        sixSets.tap()
        let changedMenu = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["目安 週6セット", "Target: 6 sets a week"])
        ).firstMatch
        XCTAssertTrue(changedMenu.waitForExistence(timeout: 3), "目安が週6セットに変わっていない")
        Thread.sleep(forTimeInterval: 1.5)

        // 慣性で止まる位置がぶれないよう、押したまま動かす。
        // 今週の日付がステータスバーの時計に重ならない所まで上げる。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.205)))
        Thread.sleep(forTimeInterval: 1.5)

        capture(named: "01-musclemap")
    }

    /// ショートカット App の Liftra のページ。Siri から呼べる操作が並ぶ。
    /// シミュレーターでは Siri が無効なので、話しかけるフレーズの一覧は出せない。
    @MainActor
    private func captureSiriShortcuts() throws {
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        // -testLanguage は撮影対象の App にしか効かないため、他の App には言語を明示して渡す。
        let language = Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "en"
        shortcuts.launchArguments = ["-AppleLanguages", "(\(language))"]
        launchFromHomeScreen(shortcuts)
        Thread.sleep(forTimeInterval: 3)

        // 初回だけ「新機能」のシートが出る。
        let whatsNew = shortcuts.buttons.matching(
            NSPredicate(format: "label IN %@", ["続ける", "Continue"])
        ).firstMatch
        if whatsNew.exists {
            whatsNew.tap()
            Thread.sleep(forTimeInterval: 1.5)
        }

        // 前回開いていた画面から始まるため、ライブラリの「アプリ」欄が見えるまで戻る。
        let liftra = shortcuts.buttons["Liftra"]
        for _ in 0..<3 where !liftra.waitForExistence(timeout: 3) {
            shortcuts.coordinate(withNormalizedOffset: BackButtonPosition).tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
        XCTAssertTrue(liftra.exists, "ショートカット App に Liftra が見つからない")
        liftra.tap()
        Thread.sleep(forTimeInterval: 2.5)

        capture(named: "06-siri")
    }

    // MARK: - 部品

    private enum TabIndex {
        static let menu = 1
        static let history = 2
        static let analytics = 3
    }

    @MainActor
    private func launch(scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [DemoScenarioLaunchKey, scenario]
        launchFromHomeScreen(app)
        // デモデータの投入とスプラッシュの終了を待つ。
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20), "起動が終わらない")
        Thread.sleep(forTimeInterval: 3)
        return app
    }

    /// 別の App が前面にあるまま起動すると、ステータスバーに「◀ 元の App」が写り込む。
    @MainActor
    private func launchFromHomeScreen(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        app.launch()
    }

    @MainActor
    private func tapTab(_ app: XCUIApplication, index: Int) {
        let tabs = app.tabBars.buttons
        guard tabs.count > index else {
            XCTFail("タブが \(index + 1) 個未満: \(tabs.count)")
            return
        }
        tabs.element(boundBy: index).tap()
        Thread.sleep(forTimeInterval: 2.5)
    }

    @MainActor
    private func capture(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// アプリ側の DemoData.launchKey と揃える。UI テストからはアプリのモジュールを import できない。
private let DemoScenarioLaunchKey = "-LiftraDemoScenario"

/// ショートカット App の左上の戻るボタンの位置。ラベルが言語と画面で変わるため位置で押す。
private let BackButtonPosition = CGVector(dx: 0.095, dy: 0.088)

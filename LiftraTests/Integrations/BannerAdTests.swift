import CoreGraphics
import Foundation
import Testing
@testable import Liftra

struct AdsConfigurationTests {
    private static let testUnitID = "ca-app-pub-3940256099942544/2435281174"

    private func unitID(
        _ value: Any?,
        tests: Bool = false,
        demo: Bool = false,
        demoAds: Bool = false,
        debug: Bool = false,
        distribution: AppDistribution = .appStore
    ) async -> String? {
        await AdsConfiguration.bannerUnitID(
            infoValue: value,
            isRunningTests: tests,
            isDemo: demo,
            showsAdsInDemo: demoAds,
            isDebugBuild: debug,
            readDistribution: { distribution }
        )
    }

    @Test func AppStore版では設定した枠IDで広告を出す() async {
        #expect(await unitID("unit", distribution: .appStore) == "unit")
    }

    @Test func TestFlight版ではテスト用の枠IDで広告を出す() async {
        #expect(await unitID("unit", distribution: .testFlight) == Self.testUnitID)
    }

    @Test func 配布元が分からなければ広告を出さない() async {
        #expect(await unitID("unit", distribution: .unknown) == nil)
    }

    @Test func Debugでは配布元を調べず設定した枠IDで広告を出す() async {
        let result = await AdsConfiguration.bannerUnitID(
            infoValue: "unit",
            isRunningTests: false,
            isDemo: false,
            showsAdsInDemo: false,
            isDebugBuild: true,
            readDistribution: {
                Issue.record("Debug では配布元を調べない")
                return .unknown
            }
        )
        #expect(result == "unit")
    }

    @Test func Debugビルドを見分ける() {
        #expect(AdsConfiguration.isDebugBuild)
    }

    @Test func Debugに設定した枠IDはテスト用のもの() {
        let configured = Bundle.main.object(forInfoDictionaryKey: AdsConfiguration.bannerUnitIDKey) as? String
        #expect(configured == Self.testUnitID)
    }

    @Test(arguments: [AppDistribution.testFlight, .appStore, .unknown])
    func 枠IDが無いか空ならどの配布元でも広告を出さない(distribution: AppDistribution) async {
        #expect(await unitID(nil, distribution: distribution) == nil)
        #expect(await unitID("", distribution: distribution) == nil)
        #expect(await unitID("", debug: true, distribution: distribution) == nil)
    }

    @Test func テスト中は広告を出さない() async {
        #expect(await unitID("unit", tests: true) == nil)
        #expect(await unitID("unit", tests: true, debug: true) == nil)
    }

    @Test func デモでは指定したときだけ広告を出す() async {
        #expect(await unitID("unit", demo: true, debug: true) == nil)
        #expect(await unitID("unit", demo: true, demoAds: true, debug: true) == "unit")
    }

    @Test func 記録画面では3種目ごとに広告を出す() {
        #expect((0...9).filter(AdsConfiguration.showsRecordingAd(afterExercise:)) == [3, 6, 9])
    }
}

struct BannerAdStateTests {
    @Test func 届くまでは場所を取らない() {
        #expect(!BannerAdState().isVisible)
    }

    @Test func 届いたら広告の高さだけ開く() {
        let state = BannerAdState().received(height: 80)
        #expect(state.isVisible)
        #expect(state.height == 80)
    }

    @Test func 失敗したら閉じたままで次に画面を開いたとき読み直す() {
        let failed = BannerAdState().failed()
        #expect(!failed.isVisible)
        #expect(failed.retriedIfFailed().attempt == 1)
        #expect(failed.retriedIfFailed().retriedIfFailed().attempt == 1)
    }

    @Test func 更新に失敗しても前の広告を残す() {
        let state = BannerAdState().received(height: 80).failed()
        #expect(state.height == 80)
        #expect(state.retriedIfFailed().attempt == 0)
    }

    @Test func 場所を空けておく画面でも失敗したら空白を残さない() {
        #expect(BannerAdState().openHeight(reserving: 50) == 50)
        #expect(BannerAdState().received(height: 40).openHeight(reserving: 50) == 50)
        #expect(BannerAdState().failed().openHeight(reserving: 50) == 0)
    }

    @Test func 場所を空けない画面では届いた高さだけ開く() {
        #expect(BannerAdState().openHeight(reserving: nil) == 0)
        #expect(BannerAdState().received(height: 40).openHeight(reserving: nil) == 40)
    }
}

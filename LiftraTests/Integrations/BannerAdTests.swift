import CoreGraphics
import Testing
@testable import Liftra

struct AdsConfigurationTests {
    private func unitID(_ value: Any?, tests: Bool = false, demo: Bool = false, demoAds: Bool = false) -> String? {
        AdsConfiguration.bannerUnitID(infoValue: value, isRunningTests: tests, isDemo: demo, showsAdsInDemo: demoAds)
    }

    @Test func 枠IDがあれば広告を出す() {
        #expect(unitID("unit") == "unit")
    }

    @Test func 枠IDが無いか空なら広告を出さない() {
        #expect(unitID(nil) == nil)
        #expect(unitID("") == nil)
    }

    @Test func テスト中は広告を出さない() {
        #expect(unitID("unit", tests: true) == nil)
    }

    @Test func デモでは指定したときだけ広告を出す() {
        #expect(unitID("unit", demo: true) == nil)
        #expect(unitID("unit", demo: true, demoAds: true) == "unit")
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

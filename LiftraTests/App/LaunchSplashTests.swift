import Testing
@testable import Liftra

struct LaunchSplashTests {
    @Test func 普段は約1秒見せてから0点3秒で消す() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: false, isAutomated: false))

        #expect(splash.holdSeconds == 1.0)
        #expect(splash.fadeSeconds == 0.3)
    }

    @Test func 視差効果を減らす設定ならフェードせずに切り替える() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: true, isAutomated: false))

        #expect(splash.holdSeconds == 1.0)
        #expect(splash.fadeSeconds == 0)
    }

    @Test func テストやデモデータの起動では出さない() {
        #expect(LaunchSplash.make(reduceMotion: false, isAutomated: true) == nil)
    }
}

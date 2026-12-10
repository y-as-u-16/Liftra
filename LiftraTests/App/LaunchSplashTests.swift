import Testing
import UIKit
@testable import Liftra

struct LaunchSplashTests {
    @Test func 普段は0点35秒見せてから0点3秒で消す() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: false, isAutomated: false))

        #expect(splash.holdSeconds == 0.35)
        #expect(splash.fadeSeconds == 0.3)
    }

    @Test func 視差効果を減らす設定ならフェードせずに切り替える() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: true, isAutomated: false))

        #expect(splash.holdSeconds == 0.35)
        #expect(splash.fadeSeconds == 0)
    }

    @Test func テストやデモデータの起動では出さない() {
        #expect(LaunchSplash.make(reduceMotion: false, isAutomated: true) == nil)
    }

    @Test func 起動マークは数値を変えずにDisplayP3として読み替える() throws {
        let original = UIImage(resource: .launchMark)
        let originalImage = try #require(original.cgImage)

        let image = try #require(original.readAsDisplayP3())
        let reinterpreted = try #require(image.cgImage)

        #expect(reinterpreted.colorSpace?.name == CGColorSpace.displayP3)
        #expect(reinterpreted.dataProvider?.data == originalImage.dataProvider?.data)
        #expect(image.scale == original.scale)
    }
}

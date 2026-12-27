import Foundation
import Testing
@testable import Liftra

/// 設定画面から開くページ（Issue #152）。
struct SupportSiteTests {
    @Test func 日本語の表示では日本語のプライバシーポリシーを開く() {
        #expect(SupportSite.privacyPolicy(languageCode: "ja").absoluteString == "https://y-as-u-16.github.io/privacy/liftra/")
    }

    @Test(arguments: ["en", "fr", "zh-Hans", ""]) func 日本語以外の表示では英語のプライバシーポリシーを開く(code: String) {
        #expect(SupportSite.privacyPolicy(languageCode: code).absoluteString == "https://y-as-u-16.github.io/privacy/liftra/en/")
    }

    @Test func サポートは言語によらず同じページを開く() {
        #expect(SupportSite.support.absoluteString == "https://y-as-u-16.github.io/support/")
    }

    @Test func 利用規約はAppleの標準の使用許諾契約を開く() {
        #expect(SupportSite.termsOfUse.absoluteString == "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    }
}

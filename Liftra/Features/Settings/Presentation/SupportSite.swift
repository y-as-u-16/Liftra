import Foundation

/// 運営者の紹介サイト。App Store Connect に登録した URL と同じページを開く（fastlane/metadata の *_url.txt）。
enum SupportSite {
    static let support = URL(string: "https://y-as-u-16.github.io/support/")!
    /// Apple の標準の使用許諾契約。独自の利用規約は作らない。
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static func privacyPolicy(languageCode: String) -> URL {
        languageCode == "ja" ? japanesePrivacyPolicy : englishPrivacyPolicy
    }

    private static let japanesePrivacyPolicy = URL(string: "https://y-as-u-16.github.io/privacy/liftra/")!
    private static let englishPrivacyPolicy = URL(string: "https://y-as-u-16.github.io/privacy/liftra/en/")!
}

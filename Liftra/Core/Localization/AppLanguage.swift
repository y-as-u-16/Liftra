import Foundation

enum AppLanguage {
    static var currentCode: String {
        Locale.current.language.languageCode?.identifier ?? Exercise.fallbackLanguageCode
    }

    /// 端末の言語ではなく、画面の文言に実際に使われている言語。対応していない言語の端末では英語になる。
    static var displayedCode: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }
}

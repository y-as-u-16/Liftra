import Foundation

enum AppLanguage {
    static var currentCode: String {
        Locale.current.language.languageCode?.identifier ?? Exercise.fallbackLanguageCode
    }
}

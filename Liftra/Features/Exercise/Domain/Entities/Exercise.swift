import Foundation

struct Exercise: Identifiable, Equatable, Sendable {
    static let fallbackLanguageCode = "en"

    let id: UUID
    let masterKey: String?
    let names: [String: String]
    let aliases: [String]
    let isCustom: Bool

    func displayName(languageCode: String?) -> String {
        if let languageCode, let name = names[languageCode] {
            return name
        }
        return names[Self.fallbackLanguageCode] ?? names.values.sorted().first ?? ""
    }

    var searchTerms: [String] {
        Array(names.values) + aliases
    }
}

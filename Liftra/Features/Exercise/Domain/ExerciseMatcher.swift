import Foundation

enum ExerciseMatcher {
    private static let ignoredSymbols: Set<Character> = ["・", "-", "_", ".", "·"]

    // Siri の書き起こしは「べんち」「ﾍﾞﾝﾁ」「Bench」のように表記が揺れるため、比較前に揃える。
    static func normalize(_ text: String) -> String {
        let folded = text.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: nil
        )
        let katakana = folded.applyingTransform(.hiraganaToKatakana, reverse: false) ?? folded
        return String(katakana.filter { !$0.isWhitespace && !ignoredSymbols.contains($0) })
    }

    static func search(_ exercises: [Exercise], query: String) -> [Exercise] {
        let needle = normalize(query)
        guard !needle.isEmpty else { return [] }

        return exercises.enumerated()
            .compactMap { index, exercise in
                rank(exercise, needle: needle).map { (exercise, $0, index) }
            }
            .sorted { ($0.1, $0.2) < ($1.1, $1.2) }
            .map(\.0)
    }

    static func exactMatch(in exercises: [Exercise], name: String) -> Exercise? {
        let needle = normalize(name)
        return exercises.first { exercise in
            exercise.searchTerms.contains { normalize($0) == needle }
        }
    }

    static func firstMatch(in exercises: [Exercise], names: [String]) -> Exercise? {
        names.lazy.compactMap { exactMatch(in: exercises, name: $0) }.first
    }

    private static func rank(_ exercise: Exercise, needle: String) -> Int? {
        let terms = exercise.searchTerms.map(normalize)
        if terms.contains(needle) { return 0 }
        if terms.contains(where: { $0.hasPrefix(needle) }) { return 1 }
        if terms.contains(where: { $0.contains(needle) }) { return 2 }
        return nil
    }
}

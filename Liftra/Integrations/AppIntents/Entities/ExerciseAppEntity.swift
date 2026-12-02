import AppIntents
import Foundation

struct ExerciseAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Exercise"
    static var defaultQuery: ExerciseQuery { ExerciseQuery() }

    let id: UUID
    let name: String
    let synonyms: [String]

    init(exercise: Exercise, languageCode: String = AppLanguage.currentCode) {
        let name = exercise.displayName(languageCode: languageCode)
        id = exercise.id
        self.name = name
        synonyms = exercise.searchTerms.filter { $0 != name }
    }

    // synonyms を渡すと、Siri が「ベンチ」のような別名でも種目を解決できる。
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            synonyms: synonyms.map { "\($0)" }
        )
    }
}

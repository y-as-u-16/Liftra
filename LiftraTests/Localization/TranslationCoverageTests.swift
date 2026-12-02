import Foundation
import Testing
@testable import Liftra

// 文字列カタログのキーがコードとずれると、例外も出ずに英語のまま表示される。
// 日本語の結果が英語と異なることを確かめ、キーのずれを検出する。
struct TranslationCoverageTests {
    private func render(_ resource: LocalizedStringResource, language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    private static let set = WorkoutSet.fixture()

    static let resources: [(String, LocalizedStringResource)] = [
        ("LogSetIntent.title", LogSetIntent.title),
        ("LogCurrentExerciseSetIntent.title", LogCurrentExerciseSetIntent.title),
        ("RepeatLastSetIntent.title", RepeatLastSetIntent.title),
        ("UndoLastSetIntent.title", UndoLastSetIntent.title),
        ("SetMessages.logged", SetMessages.logged(set)),
        ("SetMessages.undone", SetMessages.undone(set)),
        ("SetMessages.summary", SetMessages.summary(set)),
        ("WorkoutError.invalidWeight", WorkoutError.invalidWeight.localizedStringResource),
        ("WorkoutError.invalidReps", WorkoutError.invalidReps.localizedStringResource),
        ("WorkoutError.exerciseNotFound", WorkoutError.exerciseNotFound.localizedStringResource),
        ("WorkoutError.noPreviousSet", WorkoutError.noPreviousSet.localizedStringResource),
        ("ExerciseError.emptyName", ExerciseError.emptyName.localizedStringResource),
        ("ExerciseError.nameTooLong", ExerciseError.nameTooLong.localizedStringResource),
        ("ExerciseError.duplicate", ExerciseError.duplicate(existingName: "ベンチプレス").localizedStringResource),
        ("ErrorMessages.unexpected", ErrorMessages.unexpected),
    ]

    @Test(arguments: resources)
    func 日本語の翻訳が存在する(name: String, resource: LocalizedStringResource) {
        let japanese = render(resource, language: "ja")
        let english = render(resource, language: "en")

        #expect(japanese != english, "\(name) に日本語訳がありません: \(english)")
    }
}

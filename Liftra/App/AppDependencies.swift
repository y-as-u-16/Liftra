import Foundation
import SwiftData

/// Composition Root。画面と App Intent は、ここで組み立てた同じ UseCase を使う（設計書 6.2）。
final class AppDependencies: Sendable {
    let logSet: LogSetUseCase
    let logCurrentExerciseSet: LogCurrentExerciseSetUseCase
    let repeatLastSet: RepeatLastSetUseCase
    let undoLastSet: UndoLastSetUseCase
    let getRecentSets: GetRecentSetsUseCase
    let getExercises: GetExercisesUseCase
    let searchExercises: SearchExercisesUseCase
    let addCustomExercise: AddCustomExerciseUseCase

    init(
        container: ModelContainer,
        builtIns: any BuiltInExerciseSource = BundledExerciseCatalog(),
        languageCode: String = AppLanguage.currentCode
    ) {
        // リポジトリは1つずつだけ作って共有する。actor を複数作ると直列化が効かなくなる。
        let sets = SwiftDataWorkoutSetRepository(modelContainer: container)
        let exercises = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        let logSet = LogSetUseCase(sets: sets, exercises: exercises, languageCode: languageCode)

        self.logSet = logSet
        logCurrentExerciseSet = LogCurrentExerciseSetUseCase(sets: sets, logSet: logSet)
        repeatLastSet = RepeatLastSetUseCase(sets: sets)
        undoLastSet = UndoLastSetUseCase(sets: sets)
        getRecentSets = GetRecentSetsUseCase(sets: sets)
        getExercises = GetExercisesUseCase(repository: exercises)
        searchExercises = SearchExercisesUseCase(repository: exercises)
        addCustomExercise = AddCustomExerciseUseCase(repository: exercises, languageCode: languageCode)
    }

    static func live() -> AppDependencies {
        do {
            return AppDependencies(container: try LiftraModelContainer.make())
        } catch {
            // ストアを開けないまま起動すると記録が保存されずに消えるため、黙って続行しない。
            fatalError("Failed to open the data store: \(error)")
        }
    }
}

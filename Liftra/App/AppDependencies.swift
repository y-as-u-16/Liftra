import Foundation
import SwiftData

/// Composition Root。画面と App Intent は、ここで組み立てた同じ UseCase を使う（設計書 6.2）。
final class AppDependencies: Sendable {
    let startWorkout: StartWorkoutUseCase
    let finishWorkout: FinishWorkoutUseCase
    let addExerciseToWorkout: AddExerciseToWorkoutUseCase
    let logSet: LogSetUseCase
    let logCurrentExerciseSet: LogCurrentExerciseSetUseCase
    let repeatLastSet: RepeatLastSetUseCase
    let undoLastSet: UndoLastSetUseCase
    let getActiveWorkout: GetActiveWorkoutUseCase
    let getRecentWorkouts: GetRecentWorkoutsUseCase
    let getWeeklySummary: GetWeeklySummaryUseCase
    let getPreviousRecord: GetPreviousRecordUseCase
    let getExercises: GetExercisesUseCase
    let searchExercises: SearchExercisesUseCase
    let addCustomExercise: AddCustomExerciseUseCase
    let editWorkout: EditWorkoutUseCase
    let startWorkoutFromRoutine: StartWorkoutFromRoutineUseCase
    let getRoutines: GetRoutinesUseCase
    let saveRoutine: SaveRoutineUseCase
    let deleteRoutine: DeleteRoutineUseCase
    let reorderRoutines: ReorderRoutinesUseCase
    let applySplitTemplate: ApplySplitTemplateUseCase
    let getNextRoutine: GetNextRoutineUseCase
    let restTimer: RestTimerUseCase

    init(
        container: ModelContainer,
        builtIns: any BuiltInExerciseSource = BundledExerciseCatalog(),
        languageCode: String = AppLanguage.currentCode,
        defaultWorkoutName: String = String(localized: "Workout"),
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init,
        onActiveWorkoutChanged: @escaping @Sendable (Workout?) async -> Void = { _ in }
    ) {
        // リポジトリは1つずつだけ作って共有する。actor を複数作ると直列化が効かなくなる。
        let workouts = NotifyingWorkoutRepository(
            inner: SwiftDataWorkoutRepository(modelContainer: container),
            onActiveWorkoutChanged: onActiveWorkoutChanged
        )
        let exercises = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        let routines = SwiftDataRoutineRepository(modelContainer: container)

        startWorkout = StartWorkoutUseCase(workouts: workouts, defaultName: defaultWorkoutName, now: now)
        finishWorkout = FinishWorkoutUseCase(workouts: workouts, now: now)
        addExerciseToWorkout = AddExerciseToWorkoutUseCase(
            workouts: workouts,
            exercises: exercises,
            defaultWorkoutName: defaultWorkoutName,
            languageCode: languageCode,
            now: now
        )
        logSet = LogSetUseCase(
            workouts: workouts,
            exercises: exercises,
            defaultWorkoutName: defaultWorkoutName,
            languageCode: languageCode,
            now: now
        )
        logCurrentExerciseSet = LogCurrentExerciseSetUseCase(workouts: workouts, now: now)
        repeatLastSet = RepeatLastSetUseCase(workouts: workouts, defaultWorkoutName: defaultWorkoutName, now: now)
        undoLastSet = UndoLastSetUseCase(workouts: workouts)
        getActiveWorkout = GetActiveWorkoutUseCase(workouts: workouts)
        getRecentWorkouts = GetRecentWorkoutsUseCase(workouts: workouts)
        getWeeklySummary = GetWeeklySummaryUseCase(workouts: workouts, calendar: calendar, now: now)
        getPreviousRecord = GetPreviousRecordUseCase(workouts: workouts)
        getExercises = GetExercisesUseCase(repository: exercises)
        searchExercises = SearchExercisesUseCase(repository: exercises)
        addCustomExercise = AddCustomExerciseUseCase(repository: exercises, languageCode: languageCode)
        editWorkout = EditWorkoutUseCase(workouts: workouts, now: now)
        startWorkoutFromRoutine = StartWorkoutFromRoutineUseCase(
            workouts: workouts,
            routines: routines,
            exercises: exercises,
            languageCode: languageCode,
            now: now
        )
        getRoutines = GetRoutinesUseCase(routines: routines)
        saveRoutine = SaveRoutineUseCase(routines: routines)
        deleteRoutine = DeleteRoutineUseCase(routines: routines)
        reorderRoutines = ReorderRoutinesUseCase(routines: routines)
        applySplitTemplate = ApplySplitTemplateUseCase(routines: routines)
        getNextRoutine = GetNextRoutineUseCase(routines: routines, workouts: workouts)
        restTimer = RestTimerUseCase(workouts: workouts, now: now)
    }
}

/// ストアを開けたかどうかを保持し、画面と Siri に同じ結果を渡す。
/// 開けないまま落とすと、Siri から呼ぶたびに理由の分からない失敗が続くため、失敗も値として持つ。
final class DependencyProvider: Sendable {
    let result: Result<AppDependencies, StoreUnavailableError>

    init(result: Result<AppDependencies, StoreUnavailableError>) {
        self.result = result
    }

    static func live() -> DependencyProvider {
        do {
            return DependencyProvider(result: .success(AppDependencies(
                container: try LiftraModelContainer.make(),
                onActiveWorkoutChanged: { workout in
                    await RestTimerNotifications().sync(workout)
                    await RestLiveActivityController().sync(workout)
                }
            )))
        } catch {
            return DependencyProvider(result: .failure(StoreUnavailableError(underlying: error)))
        }
    }

    func dependencies() throws -> AppDependencies {
        try result.get()
    }
}

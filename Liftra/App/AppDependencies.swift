import Foundation
import OSLog
import SwiftData

/// Composition Root。画面と App Intent は、ここで組み立てた同じ UseCase を使う（設計書 6.2）。
final class AppDependencies: Sendable {
    let startWorkout: StartWorkoutUseCase
    let finishWorkout: FinishWorkoutUseCase
    let discardWorkout: DiscardWorkoutUseCase
    let resumeWorkout: ResumeWorkoutUseCase
    let addExerciseToWorkout: AddExerciseToWorkoutUseCase
    let planExercise: PlanWorkoutExerciseUseCase
    let logSet: LogSetUseCase
    let logCurrentExerciseSet: LogCurrentExerciseSetUseCase
    let repeatLastSet: RepeatLastSetUseCase
    let undoLastSet: UndoLastSetUseCase
    let getActiveWorkout: GetActiveWorkoutUseCase
    let getRecentWorkouts: GetRecentWorkoutsUseCase
    let getWeeklySummary: GetWeeklySummaryUseCase
    let setWeeklyGoal: SetWeeklyGoalUseCase
    let getWeeklyGoal: GetWeeklyGoalUseCase
    let analyticsPreferences: AnalyticsPreferencesUseCase
    let getMuscleMap: GetMuscleMapUseCase
    let setMuscleMapPreferences: SetMuscleMapPreferencesUseCase
    let getPreviousRecord: GetPreviousRecordUseCase
    let getExercises: GetExercisesUseCase
    let searchExercises: SearchExercisesUseCase
    let addCustomExercise: AddCustomExerciseUseCase
    let archiveExercise: ArchiveExerciseUseCase
    let setExerciseNote: SetExerciseNoteUseCase
    let setExerciseMuscles: SetExerciseMusclesUseCase
    let setExerciseTrackingType: SetExerciseTrackingTypeUseCase
    let editWorkout: EditWorkoutUseCase
    let setRestDuration: SetRestDurationUseCase
    let startWorkoutFromRoutine: StartWorkoutFromRoutineUseCase
    let getRoutines: GetRoutinesUseCase
    let saveRoutine: SaveRoutineUseCase
    let duplicateRoutine: DuplicateRoutineUseCase
    let getRoutineAdditions: GetRoutineAdditionsUseCase
    let addExerciseToRoutine: AddExerciseToRoutineUseCase
    let deleteRoutine: DeleteRoutineUseCase
    let reorderRoutines: ReorderRoutinesUseCase
    let applySplitTemplate: ApplySplitTemplateUseCase
    let getSplit: GetSplitUseCase
    let setRotationEnabled: SetRotationEnabledUseCase
    let saveRotation: SaveRotationUseCase
    let chooseNextInRotation: ChooseNextInRotationUseCase
    let restTimer: RestTimerUseCase
    let getRestTimerEnabled: GetRestTimerEnabledUseCase
    let setRestTimerEnabled: SetRestTimerEnabledUseCase
    let getCompletedWorkouts: GetCompletedWorkoutsUseCase
    let getWorkout: GetWorkoutUseCase
    let getWorkoutShare: GetWorkoutShareUseCase
    let deleteWorkout: DeleteWorkoutUseCase
    let getHealthAccessStatus: GetHealthAccessStatusUseCase
    let requestHealthAccess: RequestHealthAccessUseCase
    let getBodyComposition: GetBodyCompositionUseCase
    let getHealthExportEnabled: GetHealthExportEnabledUseCase
    let setHealthExportEnabled: SetHealthExportEnabledUseCase
    let retryHealthExports: RetryPendingHealthExportsUseCase
    /// 履歴・分析の週と月の区切り、「今日」に使う。テストでは固定する。
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// 保存の後と起動時に呼ぶ副作用。デモやテストでは何もしない。
    let syncActiveWorkoutEffects: @Sendable (Workout?) async -> Void
    let requestNotificationPermission: @Sendable () async -> Void

    init(
        container: ModelContainer,
        goals: any TrainingGoalRepository = UserDefaultsTrainingGoalRepository(),
        builtIns: any BuiltInExerciseSource = BundledExerciseCatalog(),
        health: any HealthDataRepository = UnavailableHealthDataRepository(),
        languageCode: String = AppLanguage.currentCode,
        defaultWorkoutName: String = String(localized: "Workout"),
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init,
        onActiveWorkoutChanged: @escaping @Sendable (Workout?) async -> Void = { _ in },
        requestNotificationPermission: @escaping @Sendable () async -> Void = {}
    ) {
        syncActiveWorkoutEffects = onActiveWorkoutChanged
        self.requestNotificationPermission = requestNotificationPermission
        // リポジトリは1つずつだけ作って共有する。actor を複数作ると直列化が効かなくなる。
        let workouts = NotifyingWorkoutRepository(
            inner: SwiftDataWorkoutRepository(modelContainer: container),
            onActiveWorkoutChanged: onActiveWorkoutChanged
        )
        let exercises = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        let routines = SwiftDataRoutineRepository(modelContainer: container)

        startWorkout = StartWorkoutUseCase(workouts: workouts, defaultName: defaultWorkoutName, now: now)
        let exportToHealth = ExportWorkoutToHealthUseCase(goals: goals, health: health)
        finishWorkout = FinishWorkoutUseCase(workouts: workouts, now: now) { workout in
            do {
                try await exportToHealth.execute(workout)
            } catch {
                Logger.health.error("Failed to save workout to Health: \(error.localizedDescription, privacy: .public)")
            }
        }
        discardWorkout = DiscardWorkoutUseCase(workouts: workouts, now: now)
        resumeWorkout = ResumeWorkoutUseCase(workouts: workouts, now: now)
        let restTimerSetting = RestTimerSetting(goals: goals)
        addExerciseToWorkout = AddExerciseToWorkoutUseCase(
            workouts: workouts,
            exercises: exercises,
            defaultWorkoutName: defaultWorkoutName,
            languageCode: languageCode,
            now: now
        )
        planExercise = PlanWorkoutExerciseUseCase(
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
            restTimer: restTimerSetting,
            now: now
        )
        logCurrentExerciseSet = LogCurrentExerciseSetUseCase(workouts: workouts, restTimer: restTimerSetting, now: now)
        repeatLastSet = RepeatLastSetUseCase(workouts: workouts, defaultWorkoutName: defaultWorkoutName, restTimer: restTimerSetting, now: now)
        undoLastSet = UndoLastSetUseCase(workouts: workouts)
        getActiveWorkout = GetActiveWorkoutUseCase(workouts: workouts)
        getRecentWorkouts = GetRecentWorkoutsUseCase(workouts: workouts)
        getWeeklySummary = GetWeeklySummaryUseCase(workouts: workouts, goals: goals, calendar: calendar, now: now)
        setWeeklyGoal = SetWeeklyGoalUseCase(goals: goals)
        getWeeklyGoal = GetWeeklyGoalUseCase(goals: goals)
        analyticsPreferences = AnalyticsPreferencesUseCase(goals: goals)
        getMuscleMap = GetMuscleMapUseCase(workouts: workouts, exercises: exercises, goals: goals, calendar: calendar, now: now)
        setMuscleMapPreferences = SetMuscleMapPreferencesUseCase(goals: goals)
        getPreviousRecord = GetPreviousRecordUseCase(workouts: workouts)
        getExercises = GetExercisesUseCase(repository: exercises)
        searchExercises = SearchExercisesUseCase(repository: exercises)
        addCustomExercise = AddCustomExerciseUseCase(repository: exercises, languageCode: languageCode)
        archiveExercise = ArchiveExerciseUseCase(repository: exercises)
        setExerciseNote = SetExerciseNoteUseCase(repository: exercises)
        setExerciseMuscles = SetExerciseMusclesUseCase(repository: exercises)
        setExerciseTrackingType = SetExerciseTrackingTypeUseCase(repository: exercises)
        editWorkout = EditWorkoutUseCase(workouts: workouts, restTimer: restTimerSetting, now: now)
        setRestDuration = SetRestDurationUseCase(edit: editWorkout, exercises: exercises)
        startWorkoutFromRoutine = StartWorkoutFromRoutineUseCase(
            workouts: workouts,
            routines: routines,
            exercises: exercises,
            languageCode: languageCode,
            now: now
        )
        getRoutines = GetRoutinesUseCase(routines: routines)
        saveRoutine = SaveRoutineUseCase(routines: routines)
        duplicateRoutine = DuplicateRoutineUseCase(routines: routines)
        getRoutineAdditions = GetRoutineAdditionsUseCase(routines: routines, exercises: exercises)
        addExerciseToRoutine = AddExerciseToRoutineUseCase(routines: routines, exercises: exercises)
        deleteRoutine = DeleteRoutineUseCase(routines: routines)
        reorderRoutines = ReorderRoutinesUseCase(routines: routines)
        applySplitTemplate = ApplySplitTemplateUseCase(routines: routines)
        getSplit = GetSplitUseCase(routines: routines, workouts: workouts, goals: goals)
        setRotationEnabled = SetRotationEnabledUseCase(goals: goals)
        saveRotation = SaveRotationUseCase(routines: routines)
        chooseNextInRotation = ChooseNextInRotationUseCase(goals: goals, now: now)
        restTimer = RestTimerUseCase(workouts: workouts, now: now)
        getRestTimerEnabled = GetRestTimerEnabledUseCase(goals: goals)
        setRestTimerEnabled = SetRestTimerEnabledUseCase(goals: goals)
        getCompletedWorkouts = GetCompletedWorkoutsUseCase(workouts: workouts)
        getWorkout = GetWorkoutUseCase(workouts: workouts)
        getWorkoutShare = GetWorkoutShareUseCase(workouts: workouts, exercises: exercises)
        deleteWorkout = DeleteWorkoutUseCase(workouts: workouts)
        getHealthAccessStatus = GetHealthAccessStatusUseCase(health: health)
        requestHealthAccess = RequestHealthAccessUseCase(health: health)
        getBodyComposition = GetBodyCompositionUseCase(health: health)
        getHealthExportEnabled = GetHealthExportEnabledUseCase(goals: goals, health: health)
        setHealthExportEnabled = SetHealthExportEnabledUseCase(goals: goals, health: health)
        retryHealthExports = RetryPendingHealthExportsUseCase(goals: goals, health: health, workouts: workouts)
        self.calendar = calendar
        self.now = now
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
        let watch = WatchConnectivityBridge()
        let effects = ActiveWorkoutEffects(watch: watch)
        do {
            let container = try LiftraModelContainer.make()
            let goals = UserDefaultsTrainingGoalRepository()
            mergeDuplicateExercises(in: container, goals: goals)
            let dependencies = AppDependencies(
                container: container,
                goals: goals,
                health: HealthKitDataRepository(),
                onActiveWorkoutChanged: { await effects.sync($0) },
                requestNotificationPermission: { await UserNotificationScheduler.requestAuthorization() }
            )
            // Watch の問い合わせでアプリが裏で起こされたときも答えられるよう、起動処理の中で有効にする。
            let ledger = WatchCommandLedger()
            watch.start(
                provider: WatchSnapshotProvider(
                    getActiveWorkout: dependencies.getActiveWorkout,
                    getPreviousRecord: dependencies.getPreviousRecord,
                    ledger: ledger,
                    now: dependencies.now
                ),
                processor: WatchCommandProcessor(ledger: ledger, execute: WatchCommandHandler(dependencies).execute)
            )
            return DependencyProvider(result: .success(dependencies))
        } catch {
            return DependencyProvider(result: .failure(StoreUnavailableError(underlying: error)))
        }
    }

    /// 失敗しても記録は元のままで、次の起動でやり直せる。種目が2つ並ぶだけなので、起動は止めない。
    private static func mergeDuplicateExercises(in container: ModelContainer, goals: UserDefaultsTrainingGoalRepository) {
        do {
            try DuplicateExerciseMerger(container: container)
                .run(catalog: BundledExerciseCatalog().load, willSave: goals.replacePinnedExerciseIDs)
        } catch {
            Logger.persistence.error("Failed to merge duplicate exercises: \(error.localizedDescription, privacy: .public)")
        }
    }

    func dependencies() throws -> AppDependencies {
        try result.get()
    }
}

private extension Logger {
    static let health = Logger(subsystem: "com.egi-engineer.Liftra", category: "Health")
    static let persistence = Logger(subsystem: "com.egi-engineer.Liftra", category: "Persistence")
}

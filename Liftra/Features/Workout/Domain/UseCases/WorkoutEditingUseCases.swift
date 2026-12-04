import Foundation

/// 記録画面の表での編集を、実施中トレーニングへの1操作として適用する。
struct EditWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let restTimer: RestTimerSetting
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, restTimer: RestTimerSetting = .alwaysOn, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.restTimer = restTimer
        self.now = now
    }

    func execute(_ edit: WorkoutEdit) async throws -> Workout {
        // セットを足すときは前回記録の同じ順番の値を入れたい。前回記録は完了済みのトレーニングから
        // 読むため、1操作の外で読んでも食い違わない。
        let previous = try await previousRecord(for: edit)
        let date = now()
        let startsRest = await restTimer.isEnabled()
        return try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noActiveWorkout }
            let applied = try active.applying(edit, previous: previous, at: date)
            let updated = startsRest ? applied : applied.droppingRest(startedAt: date)
            return (updated, updated)
        }
    }

    private func previousRecord(for edit: WorkoutEdit) async throws -> PreviousRecord? {
        guard case .addSet(let workoutExerciseID) = edit,
              let exerciseID = try await workouts.active()?.exercises.first(where: { $0.id == workoutExerciseID })?.exerciseID,
              let workout = try await workouts.latestCompleted(containing: exerciseID) else {
            return nil
        }
        return PreviousRecord(workout: workout, exerciseID: exerciseID)
    }
}

/// 種目の休憩時間を変える。次に同じ種目をやるときもこの時間になるよう、種目の既定値にも保存する。
struct SetRestDurationUseCase: Sendable {
    private let edit: EditWorkoutUseCase
    private let exercises: any ExerciseRepository

    init(edit: EditWorkoutUseCase, exercises: any ExerciseRepository) {
        self.edit = edit
        self.exercises = exercises
    }

    func execute(workoutExerciseID: UUID, seconds: Int) async throws -> Workout {
        let updated = try await edit.execute(.setRestSeconds(workoutExerciseID: workoutExerciseID, seconds: seconds))
        if let exerciseID = updated.exercises.first(where: { $0.id == workoutExerciseID })?.exerciseID {
            _ = try await exercises.setDefaultRestSeconds(seconds, id: exerciseID)
        }
        return updated
    }
}

/// ルーティン（分割法の1日分）からトレーニングを始める。種目と予定のセットが並んだ状態で始まる。
struct StartWorkoutFromRoutineUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let routines: any RoutineRepository
    private let exercises: any ExerciseRepository
    private let languageCode: String
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        routines: any RoutineRepository,
        exercises: any ExerciseRepository,
        languageCode: String,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.routines = routines
        self.exercises = exercises
        self.languageCode = languageCode
        self.now = now
    }

    func execute(routineID: UUID) async throws -> Workout {
        guard let routine = try await routines.find(id: routineID) else { throw RoutineError.routineNotFound }
        let exerciseIDs = routine.exercises.map(\.exerciseID)
        let catalog = try await exercises.find(ids: exerciseIDs)
        var previousRecords: [UUID: PreviousRecord] = [:]
        for exerciseID in exerciseIDs {
            if let workout = try await workouts.latestCompleted(containing: exerciseID) {
                previousRecords[exerciseID] = PreviousRecord(workout: workout, exerciseID: exerciseID)
            }
        }

        let (languageCode, date) = (self.languageCode, now())
        let records = previousRecords
        return try await workouts.updateActive { active in
            guard active == nil else { throw WorkoutError.workoutAlreadyInProgress }
            let started = Workout.start(
                routine: routine,
                exercises: catalog,
                previousRecords: records,
                languageCode: languageCode,
                at: date
            )
            return (started, started)
        }
    }
}

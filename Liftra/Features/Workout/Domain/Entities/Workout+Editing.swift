import Foundation

/// 記録画面の表で行う編集（設計書 3.3）。どれも実施中トレーニングへの1操作として適用する。
enum WorkoutEdit: Equatable, Sendable {
    case addSet(workoutExerciseID: UUID)
    case updateSet(setID: UUID, weightKg: Double?, reps: Int?)
    case completeSet(setID: UUID, weightKg: Double, reps: Int, source: RecordSource)
    case uncompleteSet(setID: UUID)
    case toggleWarmup(setID: UUID)
    case removeSet(setID: UUID)
    case removeExercise(workoutExerciseID: UUID)
    case moveExercise(workoutExerciseID: UUID, offset: Int)
    case selectExercise(workoutExerciseID: UUID)
}

extension Workout {
    func applying(_ edit: WorkoutEdit, previous: PreviousRecord? = nil, at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }

        switch edit {
        case .addSet(let workoutExerciseID):
            return try addingPlannedSet(to: workoutExerciseID, previous: previous)
        case .updateSet(let setID, let weightKg, let reps):
            try Self.validateDraft(weightKg: weightKg, reps: reps)
            // 完了済みのセットを空にすると記録が壊れるため、値の修正だけを受け付ける。
            if let location = locate(setID), exercises[location.exercise].sets[location.set].completedAt != nil {
                guard weightKg != nil else { throw WorkoutError.invalidWeight }
                guard reps != nil else { throw WorkoutError.invalidReps }
            }
            return try updatingSet(setID) { set in
                set.weightKg = weightKg
                set.reps = reps
            }
        case .completeSet(let setID, let weightKg, let reps, let source):
            let input = try SetInput(weightKg: weightKg, reps: reps, source: source).validated()
            let wasCompleted = locate(setID).map { exercises[$0.exercise].sets[$0.set].completedAt != nil } ?? false
            var completed = try updatingSet(setID, activates: true) { set in
                set.weightKg = input.weightKg
                set.reps = input.reps
                set.source = input.source
                set.completedAt = date
            }
            // 完了済みのセットを直しただけなら、進行中の休憩をやり直さない。
            if !wasCompleted, let exercise = completed.activeExercise {
                completed.rest = Self.rest(after: exercise, at: date)
            }
            return completed
        case .uncompleteSet(let setID):
            return try updatingSet(setID) { $0.completedAt = nil }.clearingRest(ifItBelongsTo: setID, in: self)
        case .toggleWarmup(let setID):
            return try updatingSet(setID) { set in
                set.setType = set.setType == .warmup ? .normal : .warmup
            }
        case .removeSet(let setID):
            return try removingSet(setID).clearingRest(ifItBelongsTo: setID, in: self)
        case .removeExercise(let workoutExerciseID):
            return try removingExercise(workoutExerciseID)
        case .moveExercise(let workoutExerciseID, let offset):
            return try movingExercise(workoutExerciseID, by: offset)
        case .selectExercise(let workoutExerciseID):
            guard exercises.contains(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
            var updated = self
            updated.activeExerciseID = workoutExerciseID
            return updated
        }
    }

    /// ルーティンからトレーニングを始める。種目と予定のセットを写し取る（設計書 7.6）。
    /// 予定の値は、前回記録の同じ順番のセット → ルーティンの目標値 の順に使う（設計書 8.2）。
    static func start(
        routine: Routine,
        exercises catalog: [Exercise],
        previousRecords: [UUID: PreviousRecord],
        languageCode: String,
        at date: Date
    ) -> Workout {
        var workout = Workout.start(name: routine.name, at: date, routineID: routine.id)
        workout.exercises = routine.exercises
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { planned -> (RoutineExercise, Exercise)? in
                catalog.first { $0.id == planned.exerciseID }.map { (planned, $0) }
            }
            .enumerated()
            .map { index, pair in
                let (planned, exercise) = pair
                let previous = previousRecords[exercise.id]
                return WorkoutExercise(
                    id: UUID(),
                    exerciseID: exercise.id,
                    exerciseName: exercise.displayName(languageCode: languageCode),
                    sortOrder: index,
                    restSeconds: planned.restSeconds ?? exercise.defaultRestSeconds ?? defaultRestSeconds,
                    note: nil,
                    sets: (0..<planned.setCount).map { setIndex in
                        let suggestion = previous?.suggestedSet(at: setIndex)
                        return WorkoutSet(
                            id: UUID(),
                            sortOrder: setIndex,
                            weightKg: suggestion?.weightKg ?? planned.targetWeightKg,
                            reps: suggestion?.reps ?? planned.targetReps,
                            durationSeconds: nil,
                            setType: .normal,
                            completedAt: nil,
                            source: .manual
                        )
                    }
                )
            }
        workout.activeExerciseID = workout.exercises.first?.id
        return workout
    }

    private func addingPlannedSet(to workoutExerciseID: UUID, previous: PreviousRecord?) throws -> Workout {
        guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        let current = exercises[index].sets
        // 前回の同じ順番のセット、無ければ今回の直前のセットの値を入れておく。
        let suggestion = previous?.suggestedSet(at: current.count) ?? current.last
        var updated = self
        updated.exercises[index].sets.append(
            WorkoutSet(
                id: UUID(),
                sortOrder: current.count,
                weightKg: suggestion?.weightKg,
                reps: suggestion?.reps,
                durationSeconds: nil,
                setType: .normal,
                completedAt: nil,
                source: .manual
            )
        )
        updated.activeExerciseID = workoutExerciseID
        return updated
    }

    private func updatingSet(_ setID: UUID, activates: Bool = false, _ change: (inout WorkoutSet) -> Void) throws -> Workout {
        guard let location = locate(setID) else { throw WorkoutError.setNotFound }
        var updated = self
        change(&updated.exercises[location.exercise].sets[location.set])
        if activates {
            updated.activeExerciseID = exercises[location.exercise].id
        }
        return updated
    }

    private func removingSet(_ setID: UUID) throws -> Workout {
        guard let location = locate(setID) else { throw WorkoutError.setNotFound }
        var updated = self
        let remaining = exercises[location.exercise].sets.filter { $0.id != setID }
        updated.exercises[location.exercise].sets = Self.renumbered(remaining)
        return updated
    }

    private func removingExercise(_ workoutExerciseID: UUID) throws -> Workout {
        guard exercises.contains(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
        var updated = self
        let ordered = exercises.sorted { $0.sortOrder < $1.sortOrder }
        let removedIndex = ordered.firstIndex { $0.id == workoutExerciseID } ?? 0
        updated.exercises = Self.reordered(ordered.filter { $0.id != workoutExerciseID })
        // 消した種目の休憩が残ると、通知やロック画面が存在しない種目を指し続ける。
        if rest?.workoutExerciseID == workoutExerciseID {
            updated.rest = nil
        }
        if activeExerciseID == workoutExerciseID {
            // 消した位置に繰り上がった隣の種目を今の種目にする（最後を消したら一つ前）。
            let next = min(removedIndex, updated.exercises.count - 1)
            updated.activeExerciseID = next >= 0 ? updated.exercises[next].id : nil
        }
        return updated
    }

    private func movingExercise(_ workoutExerciseID: UUID, by offset: Int) throws -> Workout {
        var ordered = exercises.sorted { $0.sortOrder < $1.sortOrder }
        guard let from = ordered.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        let to = min(max(from + offset, 0), ordered.count - 1)
        ordered.insert(ordered.remove(at: from), at: to)
        var updated = self
        updated.exercises = Self.reordered(ordered)
        return updated
    }

    private func locate(_ setID: UUID) -> (exercise: Int, set: Int)? {
        for (exerciseIndex, exercise) in exercises.enumerated() {
            if let setIndex = exercise.sets.firstIndex(where: { $0.id == setID }) {
                return (exerciseIndex, setIndex)
            }
        }
        return nil
    }

    /// 入力途中の値の検証。空は許すが、入っている値は記録できる範囲に収める。
    private static func validateDraft(weightKg: Double?, reps: Int?) throws {
        if let weightKg, !SetInput.weightRange.contains(weightKg) { throw WorkoutError.invalidWeight }
        if let reps, !SetInput.repsRange.contains(reps) { throw WorkoutError.invalidReps }
    }

    private static func reordered(_ exercises: [WorkoutExercise]) -> [WorkoutExercise] {
        exercises.enumerated().map { index, exercise in
            var reordered = exercise
            reordered.sortOrder = index
            return reordered
        }
    }
}

private extension Workout {
    /// 休憩のもとになった種目のセットを取り消した・消したら、その休憩を止める。
    func clearingRest(ifItBelongsTo setID: UUID, in original: Workout) -> Workout {
        guard let rest,
              let exercise = original.exercises.first(where: { $0.sets.contains { $0.id == setID } }),
              exercise.id == rest.workoutExerciseID else { return self }
        var updated = self
        updated.rest = nil
        return updated
    }
}

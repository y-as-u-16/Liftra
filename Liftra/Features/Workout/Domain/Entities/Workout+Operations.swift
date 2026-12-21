import Foundation

struct SetInput: Equatable, Sendable {
    static let weightRange: ClosedRange<Double> = 0...1000
    static let repsRange: ClosedRange<Int> = 1...999

    /// nil は自重。重量を必須にするかは記録方式を知る画面側で決める（Watch・Siri の入力は常に重量付き）。
    let weightKg: Double?
    let reps: Int
    var setType: SetType = .normal
    let source: RecordSource

    func validated() throws -> SetInput {
        if let weightKg, !Self.weightRange.contains(weightKg) { throw WorkoutError.invalidWeight }
        guard Self.repsRange.contains(reps) else { throw WorkoutError.invalidReps }
        return self
    }
}

extension Workout {
    /// 種目をトレーニングに加えて「今の種目」にする。すでにあれば、それを今の種目にするだけ。
    func addingExercise(
        exerciseID: UUID,
        name: String,
        restSeconds: Int?
    ) throws -> (Workout, WorkoutExercise) {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }

        var updated = self
        if let existing = exercises.first(where: { $0.exerciseID == exerciseID }) {
            updated.activeExerciseID = existing.id
            return (updated, existing)
        }

        let added = WorkoutExercise(
            id: UUID(),
            exerciseID: exerciseID,
            exerciseName: name,
            sortOrder: (exercises.map(\.sortOrder).max() ?? -1) + 1,
            restSeconds: restSeconds ?? Self.defaultRestSeconds,
            note: nil,
            sets: []
        )
        updated.exercises.append(added)
        updated.activeExerciseID = added.id
        return (updated, added)
    }

    func addingExercise(_ exercise: Exercise, languageCode: String) throws -> (Workout, WorkoutExercise) {
        try addingExercise(
            exerciseID: exercise.id,
            name: exercise.displayName(languageCode: languageCode),
            restSeconds: exercise.defaultRestSeconds
        )
    }

    func loggingSet(
        _ input: SetInput,
        for exercise: Exercise,
        languageCode: String,
        at date: Date
    ) throws -> (Workout, LoggedSet) {
        let input = try input.validated()
        let (withExercise, target) = try addingExercise(exercise, languageCode: languageCode)
        return try withExercise.appendingSet(input, to: target.id, at: date)
    }

    func loggingSetForActiveExercise(_ input: SetInput, at date: Date) throws -> (Workout, LoggedSet) {
        let input = try input.validated()
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let active = activeExercise else { throw WorkoutError.noCurrentExercise }
        return try appendingSet(input, to: active.id, at: date)
    }

    /// 以前のセットと同じ種目・重量・回数をもう1セット記録する。前回のトレーニングのセットでもよい。
    func repeating(_ previous: LoggedSet, source: RecordSource, at date: Date) throws -> (Workout, LoggedSet) {
        guard let reps = previous.set.reps else {
            throw WorkoutError.noPreviousSet
        }
        let input = try SetInput(weightKg: previous.set.weightKg, reps: reps, setType: previous.set.setType, source: source)
            .validated()
        let (withExercise, target) = try addingExercise(
            exerciseID: previous.exerciseID,
            name: previous.exerciseName,
            restSeconds: nil
        )
        return try withExercise.appendingSet(input, to: target.id, at: date)
    }

    /// 直前に完了したセットの完了を外し、予定のセットに戻す。値は残すので、誤って取り消しても失われない。
    func removingLastSet() throws -> (Workout, LoggedSet) {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let last = lastCompletedSet else { throw WorkoutError.noSetToUndo }
        var updated = uncompleting(last)
        updated.rest = nil
        return (updated, last)
    }

    func uncompleting(_ logged: LoggedSet) -> Workout {
        var updated = self
        updated.exercises = exercises.map { exercise in
            guard exercise.id == logged.workoutExerciseID else { return exercise }
            var changed = exercise
            changed.sets = exercise.sets.map { set in
                guard set.id == logged.set.id else { return set }
                var planned = set
                planned.completedAt = nil
                return planned
            }
            return changed
        }
        return updated
    }

    /// 予定のまま残ったセットと、完了したセットの無い種目は残さない。
    /// セットが1つも無いまま終えたトレーニングは「中止」にし、履歴や週の回数に数えない。
    func finished(at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        var updated = self
        updated.exercises = exercises
            .map { exercise in
                var kept = exercise
                kept.sets = Self.renumbered(exercise.completedSets)
                return kept
            }
            .filter { !$0.sets.isEmpty }
        updated.activeExerciseID = nil
        updated.rest = nil
        updated.finishedAt = date
        updated.status = updated.completedSetCount > 0 ? .completed : .cancelled
        return updated
    }

    /// 記録したセットも残さずにやめる（Issue #57）。「中止」にして、履歴や週の回数に数えない。
    func discarded(at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        var updated = self
        updated.exercises = []
        updated.activeExerciseID = nil
        updated.rest = nil
        updated.breaks = []
        updated.finishedAt = date
        updated.status = .cancelled
        return updated
    }

    /// 種目の最初の予定のセットを埋める。予定が無ければ末尾に追加する（Siri からの記録もここを通る）。
    func appendingSet(_ input: SetInput, to workoutExerciseID: UUID, at date: Date) throws -> (Workout, LoggedSet) {
        guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }

        var updated = self
        let set: WorkoutSet
        let sets = exercises[index].sets
        // 同じ種類（ウォームアップ／通常）の予定を優先して埋める。Siri の記録で
        // ウォームアップの予定が通常セットとして埋まり、集計を狂わせないように（設計書 8.3）。
        let plannedIndex = sets.firstIndex { $0.completedAt == nil && $0.setType == input.setType }
            ?? sets.firstIndex { $0.completedAt == nil }
        if let plannedIndex {
            var filled = sets[plannedIndex]
            filled.weightKg = input.weightKg
            filled.reps = input.reps
            filled.setType = input.setType
            filled.completedAt = date
            filled.source = input.source
            updated.exercises[index].sets[plannedIndex] = filled
            set = filled
            // 埋めた予定が通常でも、記録がドロップセットなら軽い重さなので引き継がない。
            if input.setType.carriesWeightForward {
                updated = updated.carryingForward(weightKg: input.weightKg, from: sets[plannedIndex])
            }
        } else {
            set = WorkoutSet(
                id: UUID(),
                sortOrder: exercises[index].sets.count,
                weightKg: input.weightKg,
                reps: input.reps,
                durationSeconds: nil,
                setType: input.setType,
                completedAt: date,
                source: input.source
            )
            updated.exercises[index].sets.append(set)
        }
        updated.activeExerciseID = workoutExerciseID
        // 設計書 5 章「セット完了時に休憩を自動開始」。画面と Siri のどちらで記録してもここを通る。
        updated.rest = Self.rest(after: updated.exercises[index], at: date)
        return (updated, LoggedSet(workout: updated, exercise: updated.exercises[index], set: set))
    }

    static func renumbered(_ sets: [WorkoutSet]) -> [WorkoutSet] {
        sets.enumerated().map { index, set in
            var renumbered = set
            renumbered.sortOrder = index
            return renumbered
        }
    }
}

extension Workout {
    static func rest(after exercise: WorkoutExercise, at date: Date) -> RestTimer {
        let seconds = min(max(exercise.restSeconds, 1), RestTimer.maxSeconds)
        return RestTimer(workoutExerciseID: exercise.id, startedAt: date, endsAt: date.addingTimeInterval(TimeInterval(seconds)))
    }
}

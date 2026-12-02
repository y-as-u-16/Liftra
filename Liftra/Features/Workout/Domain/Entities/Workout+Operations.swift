import Foundation

struct SetInput: Equatable, Sendable {
    static let weightRange: ClosedRange<Double> = 0...1000
    static let repsRange: ClosedRange<Int> = 1...999

    let weightKg: Double
    let reps: Int
    var setType: SetType = .normal
    let source: RecordSource

    func validated() throws -> SetInput {
        guard Self.weightRange.contains(weightKg) else { throw WorkoutError.invalidWeight }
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
        guard let weightKg = previous.set.weightKg, let reps = previous.set.reps else {
            throw WorkoutError.noPreviousSet
        }
        let input = try SetInput(weightKg: weightKg, reps: reps, setType: previous.set.setType, source: source)
            .validated()
        let (withExercise, target) = try addingExercise(
            exerciseID: previous.exerciseID,
            name: previous.exerciseName,
            restSeconds: nil
        )
        return try withExercise.appendingSet(input, to: target.id, at: date)
    }

    func removingLastSet() throws -> (Workout, LoggedSet) {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let last = lastCompletedSet,
              let exerciseIndex = exercises.firstIndex(where: { $0.id == last.workoutExerciseID }) else {
            throw WorkoutError.noSetToUndo
        }

        var updated = self
        let remaining = exercises[exerciseIndex].sets.filter { $0.id != last.set.id }
        updated.exercises[exerciseIndex].sets = remaining.enumerated().map { index, set in
            var renumbered = set
            renumbered.sortOrder = index
            return renumbered
        }
        return (updated, last)
    }

    /// セットが1つも無いまま終えたトレーニングは「中止」にし、履歴や週の回数に数えない。
    func finished(at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        var updated = self
        updated.finishedAt = date
        updated.status = completedSetCount > 0 ? .completed : .cancelled
        return updated
    }

    private func appendingSet(_ input: SetInput, to workoutExerciseID: UUID, at date: Date) throws -> (Workout, LoggedSet) {
        guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }

        var updated = self
        let set = WorkoutSet(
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
        updated.activeExerciseID = workoutExerciseID
        return (updated, LoggedSet(workout: updated, exercise: updated.exercises[index], set: set))
    }
}

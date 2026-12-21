import Foundation

/// 記録画面の追加シートから種目を足す・入れ替える（Issue #80）。Siri からの記録は Workout+Operations を通る。
extension Workout {
    /// 予定のセットを1つ置いて種目を足す。今の種目に未記録のセットが残っていれば、次のセットはそちらのまま。
    /// 先に予定を決めてから順に記録する人の、記録パネルが未完了の種目を飛ばさないように。
    func addingPlannedExercise(
        _ exercise: Exercise,
        previous: PreviousRecord?,
        recentlyAdded: Set<UUID> = [],
        languageCode: String
    ) throws -> Workout {
        let isNew = !exercises.contains { $0.exerciseID == exercise.id }
        let keepsFocus = isNew && activeExercise?.hasPlannedSets == true
        let anchor = isNew ? exerciseBeforeAddition(recentlyAdded: recentlyAdded) : nil
        let (added, target) = try addingExercise(exercise, languageCode: languageCode)
        var updated = target.sets.isEmpty ? try added.addingPlannedSet(to: target.id, previous: previous) : added
        if keepsFocus {
            updated.activeExerciseID = activeExerciseID
        }
        return try anchor.map { try updated.moving(target.id, after: $0.id) } ?? updated
    }

    /// 並び順と予定のセット数を保ったまま、別の種目に差し替える。値は差し替え先の前回の記録で入れ直す。
    func replacingExercise(
        _ workoutExerciseID: UUID,
        with exercise: Exercise,
        previous: PreviousRecord?,
        languageCode: String
    ) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        let current = exercises[index]
        guard current.completedSets.isEmpty else { throw WorkoutError.exerciseHasLoggedSets }
        guard current.exerciseID != exercise.id else { return self }
        guard !exercises.contains(where: { $0.exerciseID == exercise.id }) else { throw WorkoutError.exerciseAlreadyAdded }

        let types = current.sets.isEmpty ? [SetType.normal] : current.sets.sorted { $0.sortOrder < $1.sortOrder }.map(\.setType)
        let sets = types.enumerated().map { index, type in
            let ordinal = types.prefix(index).filter { ($0 == .warmup) == (type == .warmup) }.count
            let suggestion = previous?.matchingSet(type: type, ordinal: ordinal)
            return WorkoutSet(
                id: UUID(),
                sortOrder: index,
                weightKg: suggestion?.weightKg,
                reps: suggestion?.reps,
                durationSeconds: nil,
                setType: type,
                completedAt: nil,
                source: .manual
            )
        }
        // ID を変えるのは、記録時点の種目名（exerciseName）を書き換えずに済ませるため。
        let replacement = WorkoutExercise(
            id: UUID(),
            exerciseID: exercise.id,
            exerciseName: exercise.displayName(languageCode: languageCode),
            sortOrder: current.sortOrder,
            restSeconds: exercise.defaultRestSeconds ?? Self.defaultRestSeconds,
            note: nil,
            sets: sets
        )
        var updated = self
        updated.exercises[index] = replacement
        if activeExerciseID == current.id {
            updated.activeExerciseID = replacement.id
        }
        if rest?.workoutExerciseID == current.id {
            updated.rest = nil
        }
        return updated
    }
}

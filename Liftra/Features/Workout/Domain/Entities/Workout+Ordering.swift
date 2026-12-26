import Foundation

/// 種目をやる順番（Issue #123）。
extension Workout {
    var orderedExercises: [WorkoutExercise] {
        exercises.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// 予定のセットが残っている種目を、やる順に並べる。今の種目から下へ進み、末尾まで行ったら先頭に戻る。
    /// 上に飛ばした種目を先にすると、今の種目の次に足した種目が後回しになるため。
    var upcomingExercises: [WorkoutExercise] {
        let ordered = orderedExercises
        let start = ordered.firstIndex { $0.id == activeExerciseID } ?? 0
        return (ordered[start...] + ordered[..<start]).filter(\.hasPlannedSets)
    }

    /// これから足す種目の直前に来る種目。nil なら末尾に入る。
    /// - Parameter recentlyAdded: 今の種目の間に足した種目。続けて足したときに、足した順に並べるために使う。
    func exerciseBeforeAddition(recentlyAdded: Set<UUID> = []) -> WorkoutExercise? {
        // 記録を始める前は予定を組んでいる最中なので、足した順のまま末尾に並べる。
        guard completedSetCount > 0, let active = activeExercise, !upcomingExercises.isEmpty else { return nil }
        // 今の種目を終えていれば、足した種目がそのまま今の種目になる。間に別の種目を挟まない。
        guard active.hasPlannedSets else { return active }
        let below = orderedExercises.drop { $0.id != active.id }.dropFirst()
        return below.prefix { recentlyAdded.contains($0.id) }.last ?? active
    }

    func canMoveToNext(_ workoutExerciseID: UUID) -> Bool {
        guard activeExercise != nil, workoutExerciseID != activeExerciseID else { return false }
        let others = upcomingExercises.filter { $0.id != activeExerciseID }
        return others.contains { $0.id == workoutExerciseID } && others.first?.id != workoutExerciseID
    }

    func canMoveToLast(_ workoutExerciseID: UUID) -> Bool {
        let upcoming = upcomingExercises
        return upcoming.contains { $0.id == workoutExerciseID } && upcoming.last?.id != workoutExerciseID
    }

    func movingToNext(_ workoutExerciseID: UUID) throws -> Workout {
        guard let activeExerciseID else { throw WorkoutError.noCurrentExercise }
        return try moving(workoutExerciseID, after: activeExerciseID)
    }

    /// 上に飛ばした種目があると一覧の末尾は最後にならないため、やる順番で最後の種目の後ろに置く。
    func movingToLast(_ workoutExerciseID: UUID) throws -> Workout {
        guard exercises.contains(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
        let others = upcomingExercises.filter { $0.id != workoutExerciseID }
        guard let next = others.first, let last = others.last else { return self }
        var updated = try moving(workoutExerciseID, after: last.id)
        // 記録パネルに残ると、後回しにしたことにならない。
        if workoutExerciseID == activeExerciseID {
            updated.activeExerciseID = next.id
        }
        return updated
    }

    func moving(_ workoutExerciseID: UUID, after anchorID: UUID) throws -> Workout {
        guard let moved = exercises.first(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        guard workoutExerciseID != anchorID else { return self }
        let others = orderedExercises.filter { $0.id != workoutExerciseID }
        guard let anchor = others.firstIndex(where: { $0.id == anchorID }) else { throw WorkoutError.exerciseNotFound }
        var updated = self
        updated.exercises = Self.reordered(Array(others[...anchor]) + [moved] + Array(others[(anchor + 1)...]))
        return updated
    }

    static func reordered(_ exercises: [WorkoutExercise]) -> [WorkoutExercise] {
        exercises.enumerated().map { index, exercise in
            var reordered = exercise
            reordered.sortOrder = index
            return reordered
        }
    }
}

extension WorkoutExercise {
    var hasPlannedSets: Bool {
        sets.contains { $0.completedAt == nil }
    }
}

/// 記録中に、今日の種目から次にやるものを選ぶ（Issue #145）。
extension Workout {
    /// 手つかずか途中の種目。セットをまだ置いていない種目も、これからやるものとして入れる。
    var exercisesToDo: [WorkoutExercise] {
        orderedExercises.filter { !$0.isFinished }
    }

    var finishedExercises: [WorkoutExercise] {
        orderedExercises.filter(\.isFinished)
    }

    /// やりかけの種目に残っている予定のセット。手つかずの種目は「今日はやらない」とみて数えない。
    var unfinishedSetCount: Int {
        exercises.filter { !$0.completedSets.isEmpty }.reduce(0) { $0 + $1.sets.count - $1.completedSets.count }
    }

    /// 終えると失うものがあるか。手つかずの種目が残るのは普段のことなので、それだけでは確かめない。
    var needsFinishConfirmation: Bool {
        completedSetCount == 0 || unfinishedSetCount > 0 || losesNotesOnFinish
    }
}

private extension WorkoutExercise {
    var isFinished: Bool {
        !completedSets.isEmpty && !hasPlannedSets
    }
}

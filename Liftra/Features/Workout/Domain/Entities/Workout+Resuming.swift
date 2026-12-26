import Foundation

/// 終了したトレーニングを、続きから記録する（Issue #124）。
extension Workout {
    /// 翌日の分が前の日の記録に混ざらないよう、同じ日のうちとみなせる長さにする。
    static let resumableDuration: TimeInterval = 12 * 60 * 60

    /// 終了を押し忘れて何時間もあとに終えても、その間を筋トレとして数えないための猶予。
    static let graceAfterLastSet: TimeInterval = 10 * 60

    var isResumed: Bool {
        !breaks.isEmpty
    }

    func canResume(at date: Date) -> Bool {
        guard status == .completed, let finishedAt else { return false }
        return date.timeIntervalSince(finishedAt) <= Self.resumableDuration
    }

    /// 実際に体を動かし終えたとみなす時刻。空き時間の途中なら、その始まりに寄せる。
    var activeUntil: Date? {
        guard let finishedAt else { return nil }
        let end = lastCompletedSet?.set.completedAt
            .map { min(finishedAt, $0.addingTimeInterval(Self.graceAfterLastSet)) }
            ?? finishedAt
        let resting = breaks.first { $0.start < end && end < $0.end }
        return max(resting?.start ?? end, startedAt)
    }

    /// 同じトレーニングのまま実施中に戻す。終了から今までは空き時間として控え、時間に数えない。
    /// - Parameter plan: 終える直前の内容。渡すと、終えたときに消えた予定のセットと手つかずの種目も戻す（Issue #145）。
    func resumed(at date: Date, restoring plan: Workout? = nil) throws -> Workout {
        guard canResume(at: date), let activeUntil else { throw WorkoutError.workoutNotResumable }
        var updated = self
        // 続きで何も記録せずに終えていた場合、前の空き時間は新しい空き時間に含まれる。
        updated.breaks = breaks.filter { $0.end <= activeUntil }
            + [DateInterval(start: activeUntil, end: max(date, activeUntil))]
        updated.status = .inProgress
        updated.finishedAt = nil
        updated.activeExerciseID = lastCompletedSet?.workoutExerciseID
        guard let plan, plan.id == id else { return updated }
        return updated.restoringPlan(of: plan)
    }

    /// 終えた後にも Watch の記録や取り消しが遅れて届くため、直前の内容に丸ごとは戻さず、保存済みの記録に予定を足す。
    private func restoringPlan(of plan: Workout) -> Workout {
        let planIDs = Set(plan.exercises.map(\.id))
        // 手つかずの種目は終えたときに消えるため、後から届いた記録は別の ID の種目に入っている。
        let latecomers = exercises.filter { !planIDs.contains($0.id) }
        let planned = plan.orderedExercises.map { exercise in
            let kept = exercises.first { $0.id == exercise.id }
            let late = latecomers.filter { $0.exerciseID == exercise.exerciseID }
            var restored = kept ?? exercise
            restored.sets = exercise.sets(keeping: (kept?.completedSets ?? []) + late.flatMap(\.completedSets))
            return restored
        }
        let plannedExerciseIDs = Set(planned.map(\.exerciseID))
        var updated = self
        updated.exercises = (planned + latecomers.filter { !plannedExerciseIDs.contains($0.exerciseID) })
            .enumerated()
            .map { index, exercise in
                var numbered = exercise
                numbered.sortOrder = index
                return numbered
            }
        updated.activeExerciseID = plan.activeExerciseID ?? updated.lastCompletedSet?.workoutExerciseID
        return updated
    }
}

private extension WorkoutExercise {
    /// 予定の並びに保存済みのセットを当てはめる。後から届いたセットは、予定が増えないよう空いている予定の場所に入れる。
    func sets(keeping saved: [WorkoutSet]) -> [WorkoutSet] {
        let savedByID = Dictionary(uniqueKeysWithValues: saved.map { ($0.id, $0) })
        let ownIDs = Set(sets.map(\.id))
        var late = saved.filter { !ownIDs.contains($0.id) }[...]
        let restored = sets.sorted { $0.sortOrder < $1.sortOrder }.map { set in
            if let kept = savedByID[set.id] { return kept }
            if let arrived = late.popFirst() { return arrived }
            var planned = set
            planned.completedAt = nil
            return planned
        }
        return (restored + late).enumerated().map { index, set in
            var numbered = set
            numbered.sortOrder = index
            return numbered
        }
    }
}

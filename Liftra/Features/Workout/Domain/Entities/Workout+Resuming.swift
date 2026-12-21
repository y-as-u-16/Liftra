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
    func resumed(at date: Date) throws -> Workout {
        guard canResume(at: date), let activeUntil else { throw WorkoutError.workoutNotResumable }
        var updated = self
        // 続きで何も記録せずに終えていた場合、前の空き時間は新しい空き時間に含まれる。
        updated.breaks = breaks.filter { $0.end <= activeUntil }
            + [DateInterval(start: activeUntil, end: max(date, activeUntil))]
        updated.status = .inProgress
        updated.finishedAt = nil
        updated.activeExerciseID = lastCompletedSet?.workoutExerciseID
        return updated
    }
}

import Foundation

/// 休憩タイマー。終了予定時刻だけを持ち、残り時間は表示のたびに計算する（設計書 5 章）。
/// 毎秒の値を保存しないので、アプリが止まっていても開き直せば正しい残り時間が出る。
struct RestTimer: Equatable, Sendable {
    static let extensionSeconds = 30
    static let maxSeconds = 60 * 60
    /// 休憩時間の選択肢。種目ごとに選んだ値は次回の既定にもなる。
    static let presetSeconds = [30, 45, 60, 90, 120, 150, 180, 240, 300]
    static let allowedSeconds = 1...maxSeconds

    let workoutExerciseID: UUID
    let startedAt: Date
    var endsAt: Date

    func remaining(at now: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(now))
    }

    func isRunning(at now: Date) -> Bool {
        endsAt > now
    }
}

/// 次に組むセット。休憩中の表示（Live Activity・通知・Siri の状況）に使う。
struct NextSet: Equatable, Sendable {
    let exerciseName: String
    let set: WorkoutSet
    /// ウォームアップを数えないセット番号（1 始まり）。ウォームアップなら nil。
    let number: Int?
    let plannedCount: Int
}

extension Workout {
    /// 今の種目の最初の予定のセット。今の種目に予定が無ければ、並び順で最初の予定のセット。
    var nextSet: NextSet? {
        let ordered = exercises.sorted { $0.sortOrder < $1.sortOrder }
        let candidates = (activeExercise.map { [$0] } ?? []) + ordered
        for exercise in candidates {
            let sets = exercise.sets.sorted { $0.sortOrder < $1.sortOrder }
            guard let set = sets.first(where: { $0.completedAt == nil }) else { continue }
            let working = sets.filter { $0.setType != .warmup }
            return NextSet(
                exerciseName: exercise.exerciseName,
                set: set,
                number: set.setType == .warmup ? nil : (working.firstIndex { $0.id == set.id }.map { $0 + 1 }),
                plannedCount: working.count
            )
        }
        return nil
    }

    func startingRest(for workoutExerciseID: UUID? = nil, seconds: Int? = nil, at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let exercise = exercises.first(where: { $0.id == (workoutExerciseID ?? activeExerciseID) }) else {
            throw WorkoutError.noCurrentExercise
        }
        let duration = min(max(seconds ?? exercise.restSeconds, 1), RestTimer.maxSeconds)
        var updated = self
        updated.rest = RestTimer(
            workoutExerciseID: exercise.id,
            startedAt: date,
            endsAt: date.addingTimeInterval(TimeInterval(duration))
        )
        return updated
    }

    /// 休憩を延ばす。終わった後に延ばしても意味が無いため、休憩中でなければ失敗する。
    func extendingRest(by seconds: Int = RestTimer.extensionSeconds, at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard var rest, rest.isRunning(at: date) else { throw WorkoutError.noRestTimer }
        let latest = rest.startedAt.addingTimeInterval(TimeInterval(RestTimer.maxSeconds))
        rest.endsAt = min(rest.endsAt.addingTimeInterval(TimeInterval(seconds)), latest)
        var updated = self
        updated.rest = rest
        return updated
    }

    func skippingRest(at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }
        guard let rest, rest.isRunning(at: date) else { throw WorkoutError.noRestTimer }
        var updated = self
        updated.rest = nil
        return updated
    }
}

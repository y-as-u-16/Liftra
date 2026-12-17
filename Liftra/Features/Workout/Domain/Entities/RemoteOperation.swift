import Foundation

/// 操作してから届くまでに時間が空くことがある操作（圏外の Watch など）の、対象と時刻。
/// 届いたときの状態ではなく、操作したときの状態に対して適用する。
struct RemoteOperation: Equatable, Sendable {
    let workoutID: UUID
    let issuedAt: Date
}

/// 操作した人が見ていた種目。届くまでに種目が消えていても記録を残せるよう、名前まで持つ。
struct ExerciseTarget: Equatable, Sendable {
    let workoutExerciseID: UUID
    let exerciseID: UUID
    let name: String
}

extension Workout {
    func loggingSet(_ input: SetInput, to target: ExerciseTarget, at date: Date) throws -> (Workout, LoggedSet) {
        let input = try input.validated()
        if exercises.contains(where: { $0.id == target.workoutExerciseID }) {
            return try appendingSet(input, to: target.workoutExerciseID, at: date)
        }
        let (withExercise, added) = try addingExercise(exerciseID: target.exerciseID, name: target.name, restSeconds: nil)
        return try withExercise.appendingSet(input, to: added.id, at: date)
    }

    /// すでにこの操作で記録したセット。保存した直後にアプリが止まると、同じ操作がもう一度届くため。
    func set(recordedBy operation: RemoteOperation, source: RecordSource) -> LoggedSet? {
        for exercise in exercises {
            let match = exercise.sets.first { set in
                guard set.source == source, let completedAt = set.completedAt else { return false }
                return abs(completedAt.timeIntervalSince(operation.issuedAt)) < Self.sameOperationTolerance
            }
            if let match { return LoggedSet(workout: self, exercise: exercise, set: match) }
        }
        return nil
    }

    /// 時刻を送受信するときの小数の丸めだけを許す幅。
    private static let sameOperationTolerance: TimeInterval = 0.001

    /// 遅れて届いた記録が、その後に進めた種目と休憩を巻き戻さないようにする。
    func keepingProgress(of current: Workout, madeAfter date: Date) -> Workout {
        let hasLaterSet = current.exercises.contains { exercise in
            exercise.sets.contains { $0.completedAt.map { $0 > date } ?? false }
        }
        let hasLaterRest = current.rest.map { $0.startedAt > date } ?? false
        guard hasLaterSet || hasLaterRest else { return self }
        var updated = self
        updated.activeExerciseID = current.activeExerciseID
        updated.rest = current.rest
        return updated
    }

    /// 終了したトレーニングを、終了前に操作したものとして変更する。終了時刻は変えない。
    func amendingFinished<Result>(
        by operation: RemoteOperation,
        _ transform: (Workout) throws -> (Workout, Result)
    ) throws -> (Workout, Result) {
        guard status == .completed, let finishedAt, operation.issuedAt <= finishedAt else {
            throw WorkoutError.workoutEnded
        }
        var reopened = self
        reopened.status = .inProgress
        let (updated, result) = try transform(reopened)
        let finished = try updated.finished(at: finishedAt)
        // セットが無くなると「中止」になり、履歴から消えてしまう。
        guard finished.status == .completed else { throw WorkoutError.workoutEnded }
        return (finished, result)
    }
}

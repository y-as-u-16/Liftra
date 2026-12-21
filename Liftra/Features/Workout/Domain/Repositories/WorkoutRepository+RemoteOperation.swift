import Foundation
import Synchronization

extension WorkoutRepository {
    /// 操作の対象のトレーニングだけを変更する。実施中でなければ、終了した記録に反映する。
    func update<Result: Sendable>(
        for operation: RemoteOperation,
        _ transform: @Sendable (Workout) throws -> (Workout, Result)
    ) async throws -> Result {
        do {
            return try await updateActive(for: operation, transform)
        } catch WorkoutError.workoutEnded {
            let saved = Mutex<Result?>(nil)
            let isUpdated = try await updateCompleted(id: operation.workoutID) { finished in
                let (updated, result) = try finished.amendingFinished(by: operation, transform)
                saved.withLock { $0 = result }
                return updated
            }
            if isUpdated, let result = saved.withLock({ $0 }) { return result }
            // 2手の間に続きが始まり、実施中に戻っていることがある（Issue #124）。
            return try await updateActive(for: operation, transform)
        }
    }

    private func updateActive<Result: Sendable>(
        for operation: RemoteOperation,
        _ transform: @Sendable (Workout) throws -> (Workout, Result)
    ) async throws -> Result {
        try await updateActive { active in
            guard let active, active.id == operation.workoutID else { throw WorkoutError.workoutEnded }
            return try transform(active)
        }
    }
}

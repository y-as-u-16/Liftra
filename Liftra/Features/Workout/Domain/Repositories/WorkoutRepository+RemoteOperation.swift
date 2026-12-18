import Foundation
import Synchronization

extension WorkoutRepository {
    /// 操作の対象のトレーニングだけを変更する。実施中でなければ、終了した記録に反映する。
    /// 一度終えたトレーニングは実施中に戻らないため、2手に分けても食い違わない。
    func update<Result: Sendable>(
        for operation: RemoteOperation,
        _ transform: @Sendable (Workout) throws -> (Workout, Result)
    ) async throws -> Result {
        do {
            return try await updateActive { active in
                guard let active, active.id == operation.workoutID else { throw WorkoutError.workoutEnded }
                return try transform(active)
            }
        } catch WorkoutError.workoutEnded {
            let saved = Mutex<Result?>(nil)
            let isUpdated = try await updateCompleted(id: operation.workoutID) { finished in
                let (updated, result) = try finished.amendingFinished(by: operation, transform)
                saved.withLock { $0 = result }
                return updated
            }
            guard isUpdated, let result = saved.withLock({ $0 }) else { throw WorkoutError.workoutEnded }
            return result
        }
    }
}

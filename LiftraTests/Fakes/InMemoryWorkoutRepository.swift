import Foundation
@testable import Liftra

/// SwiftDataWorkoutRepository と同じ約束（updateActive は1操作、失敗したら何も残さない）を守るインメモリ実装。
actor InMemoryWorkoutRepository: WorkoutRepository {
    private(set) var workouts: [Workout]

    init(workouts: [Workout] = []) {
        self.workouts = workouts
    }

    func active() -> Workout? {
        workouts.filter(\.isInProgress).max { $0.startedAt < $1.startedAt }
    }

    func recentCompleted(limit: Int) -> [Workout] {
        Array(completedNewestFirst().prefix(limit))
    }

    func completed(since date: Date) -> [Workout] {
        completedNewestFirst().filter { $0.startedAt >= date }
    }

    func latestCompleted(containing exerciseID: UUID) -> Workout? {
        completedNewestFirst().first { workout in
            workout.exercises.contains { $0.exerciseID == exerciseID && !$0.completedSets.isEmpty }
        }
    }

    func completed(in interval: DateInterval) -> [Workout] {
        completedNewestFirst()
            .filter { $0.startedAt >= interval.start && $0.startedAt < interval.end }
            .reversed()
    }

    func workout(id: UUID) -> Workout? {
        workouts.first { $0.id == id }
    }

    func updateCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) throws -> Bool {
        guard let current = workout(id: id), current.status == .completed else { return false }
        let updated = try transform(current)
        guard updated.id == id, updated.status == .completed else {
            throw WorkoutRepositoryError.completedWorkoutReplaced
        }
        workouts = workouts.map { $0.id == id ? updated : $0 }
        return true
    }

    func deleteCompleted(id: UUID) -> Bool {
        guard workout(id: id)?.status == .completed else { return false }
        workouts.removeAll { $0.id == id }
        return true
    }

    func resumeCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) throws -> Workout {
        guard active() == nil else { throw WorkoutError.anotherWorkoutInProgress }
        guard let current = workout(id: id), current.status == .completed else { throw WorkoutError.workoutNotFound }
        let updated = try transform(current)
        guard updated.id == id, updated.isInProgress else { throw WorkoutRepositoryError.activeWorkoutReplaced }
        workouts = workouts.map { $0.id == id ? updated : $0 }
        return updated
    }

    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) throws -> Result {
        let current = active()
        let (updated, result) = try transform(current)
        if let current {
            guard current.id == updated.id else { throw WorkoutRepositoryError.activeWorkoutReplaced }
            workouts = workouts.map { $0.id == updated.id ? updated : $0 }
        } else {
            guard updated.isInProgress else { throw WorkoutRepositoryError.newWorkoutNotInProgress }
            workouts.append(updated)
        }
        return result
    }

    private func completedNewestFirst() -> [Workout] {
        workouts.filter { $0.status == .completed }.sorted { $0.startedAt > $1.startedAt }
    }
}

import Foundation
import Testing
@testable import Liftra

/// Watch の遅れた操作を反映している途中で、続きが始まる場合（Issue #124）。
struct ResumeRaceTests {
    /// 終了済みとして反映しようとした直前に、続きが始まったことにする。
    private struct ResumingRepository: WorkoutRepository {
        let inner: InMemoryWorkoutRepository
        let resumedAt: Date

        func active() async throws -> Workout? { await inner.active() }
        func recentCompleted(limit: Int) async throws -> [Workout] { await inner.recentCompleted(limit: limit) }
        func completed(since date: Date) async throws -> [Workout] { await inner.completed(since: date) }
        func latestCompleted(containing exerciseID: UUID) async throws -> Workout? {
            await inner.latestCompleted(containing: exerciseID)
        }
        func completed(in interval: DateInterval) async throws -> [Workout] { await inner.completed(in: interval) }
        func workout(id: UUID) async throws -> Workout? { await inner.workout(id: id) }
        func deleteCompleted(id: UUID) async throws -> Bool { await inner.deleteCompleted(id: id) }

        func updateCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Bool {
            let resumable = await inner.recentCompleted(limit: 1).first
            if let resumable {
                _ = try await inner.resumeCompleted(id: resumable.id) { try $0.resumed(at: resumedAt) }
            }
            return try await inner.updateCompleted(id: id, transform)
        }

        func resumeCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Workout {
            try await inner.resumeCompleted(id: id, transform)
        }

        func updateActive<Result: Sendable>(
            _ transform: @Sendable (Workout?) throws -> (Workout, Result)
        ) async throws -> Result {
            try await inner.updateActive(transform)
        }
    }

    private let finished = Workout.fixture(startedAt: FixedClock.date, finished: true)

    private func log(to workoutID: UUID, in repository: some WorkoutRepository, at issuedAt: Date) async throws {
        let exercise = try #require(finished.exercises.first)
        let target = ExerciseTarget(workoutExerciseID: exercise.id, exerciseID: exercise.exerciseID, name: exercise.exerciseName)
        _ = try await repository.update(for: RemoteOperation(workoutID: workoutID, issuedAt: issuedAt)) { workout in
            try workout.loggingSet(.fixture(source: .appleWatch), to: target, at: issuedAt)
        }
    }

    @Test func 反映の途中で続きが始まっても記録は1回だけ実施中に入る() async throws {
        let inner = InMemoryWorkoutRepository(workouts: [finished])
        let repository = ResumingRepository(inner: inner, resumedAt: FixedClock.date.addingTimeInterval(600))

        try await log(to: finished.id, in: repository, at: FixedClock.date.addingTimeInterval(90))

        let active = try #require(await inner.active())
        #expect(active.id == finished.id)
        #expect(active.completedSetCount == finished.completedSetCount + 1)
    }

    @Test func 続きが始まった記録とは別の記録への操作は断り何も変えない() async throws {
        let inner = InMemoryWorkoutRepository(workouts: [finished])
        let repository = ResumingRepository(inner: inner, resumedAt: FixedClock.date.addingTimeInterval(600))

        await #expect(throws: WorkoutError.workoutEnded) {
            try await log(to: UUID(), in: repository, at: FixedClock.date.addingTimeInterval(90))
        }

        #expect(await inner.active()?.completedSetCount == finished.completedSetCount)
    }

    /// 実際にやったセットなので、終了から再開までの間の操作も捨てない。
    @Test func 空き時間にWatchで記録したセットも再開したあとに届けば残る() async throws {
        let inner = InMemoryWorkoutRepository(workouts: [finished])
        _ = try await inner.resumeCompleted(id: finished.id) { try $0.resumed(at: FixedClock.date.addingTimeInterval(600)) }

        try await log(to: finished.id, in: inner, at: FixedClock.date.addingTimeInterval(300))

        #expect(await inner.active()?.completedSetCount == finished.completedSetCount + 1)
    }
}

import Foundation
import Testing
@testable import Liftra

// Fake が本物と違う振る舞いをすると、それを使う全テストが嘘になるため Fake 自体も検証する。
struct InMemoryWorkoutRepositoryTests {
    @Test func 実施中が無ければtransformの結果を新しく保存する() async throws {
        let repository = InMemoryWorkoutRepository()
        let started = Workout.start(name: "A", at: FixedClock.date)

        try await repository.updateActive { _ in (started, ()) }

        #expect(await repository.active() == started)
    }

    @Test func transformが投げたら何も保存しない() async {
        let repository = InMemoryWorkoutRepository()

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await repository.updateActive { _ -> (Workout, Void) in throw WorkoutError.noActiveWorkout }
        }
        #expect(await repository.workouts.isEmpty)
    }

    @Test func 実施中を別のトレーニングに差し替えることはできない() async {
        let active = Workout.start(name: "A", at: FixedClock.date)
        let repository = InMemoryWorkoutRepository(workouts: [active])

        await #expect(throws: WorkoutRepositoryError.self) {
            try await repository.updateActive { _ in (Workout.start(name: "B", at: FixedClock.date), ()) }
        }
        #expect(await repository.workouts == [active])
    }

    @Test func 完了したトレーニングだけを新しい順に返す() async {
        let older = Workout.fixture(startedAt: FixedClock.date, finished: true)
        let newer = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(86_400), finished: true)
        let cancelled = try! Workout.start(name: "C", at: FixedClock.date).finished(at: FixedClock.date)
        let repository = InMemoryWorkoutRepository(workouts: [older, cancelled, newer])

        #expect(await repository.recentCompleted(limit: 10) == [newer, older])
    }
}

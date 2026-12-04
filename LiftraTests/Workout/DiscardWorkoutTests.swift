import Foundation
import Testing
@testable import Liftra

/// 記録したセットも残さずにトレーニングをやめる（Issue #57）。
struct DiscardWorkoutTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    @Test func 破棄すると記録したセットも履歴に残らず実施中も無くなる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        try await dependencies.discardWorkout.execute()

        #expect(try await dependencies.getActiveWorkout.execute() == nil)
        #expect(try await dependencies.getRecentWorkouts.execute(limit: 10).isEmpty)
        #expect(try await dependencies.getWeeklySummary.execute().workoutCount == 0)
    }

    @Test func 破棄した後は新しいトレーニングを始められる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.startWorkout.execute()
        try await dependencies.discardWorkout.execute()

        let started = try await dependencies.startWorkout.execute()

        #expect(started.isInProgress)
    }

    @Test func 実施中が無ければ破棄できない() async throws {
        let dependencies = try makeDependencies()

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await dependencies.discardWorkout.execute()
        }
    }

    @Test func 破棄したトレーニングは中止になり中身を持たない() throws {
        let workout = try Workout.start(name: "胸", at: FixedClock.date)
            .loggingSet(.fixture(), for: .squat, languageCode: "ja", at: FixedClock.date).0

        let discarded = try workout.discarded(at: FixedClock.date.addingTimeInterval(60))

        #expect(discarded.status == .cancelled)
        #expect(discarded.exercises.isEmpty)
        #expect(discarded.rest == nil)
        #expect(discarded.finishedAt == FixedClock.date.addingTimeInterval(60))
        #expect(throws: WorkoutError.noActiveWorkout) { try discarded.discarded(at: FixedClock.date) }
    }

    @Test @MainActor func 画面から破棄すると閉じる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()

        await viewModel.discard()

        #expect(viewModel.isFinished)
        #expect(viewModel.workout == nil)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
    }
}

import Foundation
import Testing
@testable import Liftra

/// 記録画面と、終了後の詳細・自己ベスト・分析で、セットの順番が食い違わないこと（Issue #127）。
@MainActor
struct SetOrderTests {
    private let clock = SteppingClock()
    private let dependencies: AppDependencies

    init() throws {
        dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: clock.now
        )
    }

    private func log(reps: [Int]) async throws {
        for count in reps {
            _ = try await dependencies.logSet.execute(
                exerciseID: Exercise.benchPress.id,
                input: SetInput(weightKg: 60, reps: count, source: .manual)
            )
        }
    }

    private func recheckFirstSet() async throws {
        let first = try #require(try await dependencies.getActiveWorkout.execute()?.exercises.first?.sets.first)
        _ = try await dependencies.editWorkout.execute(.uncompleteSet(setID: first.id))
        _ = try await dependencies.editWorkout.execute(
            .completeSet(setID: first.id, weightKg: first.weightKg, reps: try #require(first.reps), source: .manual)
        )
    }

    private func reloaded(_ workout: Workout) async throws -> Workout {
        try #require(try await dependencies.getWorkout.execute(id: workout.id))
    }

    /// 1セット目を5回で記録し、2セット目の後でチェックを付け直してから3セット目を記録する。
    private func finishWithFirstSetRechecked() async throws -> Workout {
        try await log(reps: [5, 4])
        try await recheckFirstSet()
        try await log(reps: [4])
        return try await dependencies.finishWorkout.execute()
    }

    @Test func チェックを付け直しても集計と詳細のセットは記録画面の順番のまま() async throws {
        let finished = try await finishWithFirstSetRechecked()

        let viewModel = WorkoutDetailViewModel(id: finished.id, dependencies: dependencies)
        await viewModel.load()
        let exercise = try #require(viewModel.workout?.exercises.first)

        #expect(exercise.completedSets.map(\.reps) == [5, 4, 4])
        #expect(exercise.workingSets.map(\.reps) == [5, 4, 4])
    }

    @Test func 続きから記録してチェックを付け直しても順番は変わらない() async throws {
        try await log(reps: [5, 4])
        let finished = try await dependencies.finishWorkout.execute()
        _ = try await dependencies.resumeWorkout.execute(id: finished.id)
        try await recheckFirstSet()
        try await log(reps: [3])

        let again = try await reloaded(try await dependencies.finishWorkout.execute())

        #expect(again.exercises.first?.workingSets.map(\.reps) == [5, 4, 3])
    }

    @Test func 自己ベストの印は画面の順番で判定し後ろの少ない回数には付かない() async throws {
        try await log(reps: [3])
        _ = try await dependencies.finishWorkout.execute()
        let finished = try await finishWithFirstSetRechecked()

        let viewModel = WorkoutDetailViewModel(id: finished.id, dependencies: dependencies)
        await viewModel.load()
        let sets = try #require(viewModel.workout?.exercises.first?.sets)

        #expect(viewModel.recordMarks[sets[0].id]?.contains(.estimatedOneRepMax) == true)
        #expect(viewModel.recordMarks[sets[1].id] == nil)
        #expect(viewModel.recordMarks[sets[2].id] == nil)
    }

    @Test func 分析に出す各セットも記録画面の順番にする() async throws {
        let finished = try await reloaded(try await finishWithFirstSetRechecked())

        let point = try #require(ExerciseProgress.points(for: Exercise.benchPress.id, in: [finished]).first)

        #expect(point.sets.map(\.reps) == [5, 4, 4])
    }

    @Test func 配列の並びによらずセット順で返す() throws {
        var exercise = try #require(Workout.fixture(plan: [(.benchPress, [(60, 5), (60, 4), (60, 3)])]).exercises.first)
        exercise.sets.reverse()

        #expect(exercise.completedSets.map(\.reps) == [5, 4, 3])
        #expect(exercise.workingSets.map(\.reps) == [5, 4, 3])
    }
}

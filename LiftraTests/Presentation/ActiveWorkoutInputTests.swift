import Foundation
import Testing
@testable import Liftra

/// トレーニング中の入力のしやすさ（Issue #78）。
@MainActor
struct ActiveWorkoutInputTests {
    private func makeSUT() throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        return (ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja"), dependencies)
    }

    private func nextSet(_ viewModel: ActiveWorkoutViewModel) throws -> WorkoutSet {
        try #require(viewModel.workout?.nextSet?.set)
    }

    @Test func 次に記録するセットの行を指す() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        #expect(viewModel.nextSetID == nil)
        await viewModel.addExercise(.squat)
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        let sets = try #require(viewModel.exercises.first?.sets)

        #expect(viewModel.nextSetID == sets[0].id)
        await viewModel.complete(sets[0], weightText: "100", repsText: "5")

        #expect(viewModel.nextSetID == sets[1].id)
    }

    @Test func 下部の重量と回数は直接入力できる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.setNextWeight("142,5")
        await viewModel.setNextReps("8")

        let set = try nextSet(viewModel)
        #expect(set.weightKg == 142.5)
        #expect(set.reps == 8)
        #expect(viewModel.errorMessage == nil)
    }

    @Test(arguments: ["", "abc", "-5"])
    func 下部の重量に数として使えない値を入れると変えずに知らせる(text: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.setNextWeight("100")

        await viewModel.setNextWeight(text)

        #expect(try nextSet(viewModel).weightKg == 100)
        #expect(viewModel.errorMessage != nil)
    }

    @Test(arguments: ["", "0", "2.5", "x"])
    func 下部の回数に数として使えない値を入れると変えずに知らせる(text: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.setNextReps("5")

        await viewModel.setNextReps(text)

        #expect(try nextSet(viewModel).reps == 5)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 休憩タイマーがオフのままセットを記録したら使うか勧める() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        #expect(!viewModel.isRestTimerEnabled)
        #expect(!viewModel.suggestsRestTimer)

        await viewModel.complete(try nextSet(viewModel), weightText: "100", repsText: "5")

        #expect(viewModel.suggestsRestTimer)
    }

    @Test func 勧めから休憩タイマーをオンにすると設定に残り勧めは消える() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.complete(try nextSet(viewModel), weightText: "100", repsText: "5")

        await viewModel.enableRestTimer()

        #expect(viewModel.isRestTimerEnabled)
        #expect(!viewModel.suggestsRestTimer)
        #expect(await dependencies.getRestTimerEnabled.execute())
    }
}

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

    /// 画面のボタンと同じく、押した順に MainActor へ積んで続けて走らせる。
    /// async let は子タスクが別の実行場所を経て戻るため順番が入れ替わり、CI でときどき落ちた。
    private func pressInOrder(_ actions: (@MainActor () async -> Void)...) async {
        let tasks = actions.map { action in Task { @MainActor in await action() } }
        for task in tasks {
            await task.value
        }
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

    @Test(arguments: [("0", 0.0), ("1000", 1000.0), (" 100 ", 100.0)])
    func 下部の重量は範囲の端まで入る(text: String, expected: Double) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.setNextWeight(text)

        #expect(try nextSet(viewModel).weightKg == expected)
        #expect(viewModel.errorMessage == nil)
    }

    @Test(arguments: ["1000.5", "nan", "inf"])
    func 下部の重量は範囲の外を入れると変えずに知らせる(text: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.setNextWeight("100")

        await viewModel.setNextWeight(text)

        #expect(try nextSet(viewModel).weightKg == 100)
        #expect(viewModel.errorMessage != nil)
    }

    @Test(arguments: [("1", 1), ("999", 999)])
    func 下部の回数は範囲の端まで入る(text: String, expected: Int) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.setNextReps(text)

        #expect(try nextSet(viewModel).reps == expected)
    }

    @Test func 下部の回数は上限を超えると変えずに知らせる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.setNextReps("5")

        await viewModel.setNextReps("1000")

        #expect(try nextSet(viewModel).reps == 5)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 全セット記録済みで直接入力しても記録済みのセットは変わらない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.complete(try nextSet(viewModel), weightText: "100", repsText: "5")
        #expect(viewModel.nextSetID == nil)

        await viewModel.setNextWeight("50")
        await viewModel.setNextReps("2")

        let set = try #require(viewModel.exercises.first?.sets.first)
        #expect(set.weightKg == 100)
        #expect(set.reps == 5)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 直接入力の直後に記録すると入力した値で記録される() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.setNextReps("5")

        await pressInOrder(
            { await viewModel.setNextWeight("120") },
            { await viewModel.recordNext() }
        )

        let set = try #require(viewModel.exercises.first?.sets.first)
        #expect(set.weightKg == 120)
        #expect(set.completedAt != nil)
    }

    @Test func 直接入力は保存中でも捨てずに後から反映する() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let exercise = try #require(viewModel.exercises.first)

        await pressInOrder(
            { await viewModel.addSet(to: exercise) },
            { await viewModel.setNextWeight("80") }
        )

        #expect(viewModel.exercises.first?.sets.count == 2)
        #expect(try nextSet(viewModel).weightKg == 80)
    }

    @Test func 入力を待つ間に次のセットへ進んだら後のセットには書き込まない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        let sets = try #require(viewModel.exercises.first?.sets)

        await pressInOrder(
            { await viewModel.complete(sets[0], weightText: "100", repsText: "5") },
            { await viewModel.setNextWeight("80") }
        )

        let saved = try #require(viewModel.exercises.first?.sets)
        #expect(saved[0].weightKg == 100)
        #expect(saved[1].weightKg != 80)
    }

    @Test func 記録を取り消すと次のセットの行が戻る() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let first = try nextSet(viewModel)
        await viewModel.complete(first, weightText: "100", repsText: "5")
        #expect(viewModel.nextSetID == nil)

        await viewModel.uncomplete(try #require(viewModel.exercises.first?.sets.first))

        #expect(viewModel.nextSetID == first.id)
        #expect(!viewModel.suggestsRestTimer)
    }

    @Test func 休憩タイマーがオンなら記録しても勧めない() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await dependencies.setRestTimerEnabled.execute(true)
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.complete(try nextSet(viewModel), weightText: "100", repsText: "5")

        #expect(!viewModel.suggestsRestTimer)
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

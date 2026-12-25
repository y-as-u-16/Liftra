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

    @Test func 表で打った直後に下部の記録を押すと打った値で記録される() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")

        await pressInOrder(
            { await viewModel.fillNextSet(weight: "120", reps: "3") },
            { await viewModel.recordNext() }
        )

        let set = try #require(viewModel.exercises.first?.completedSets.first)
        #expect(set.weightKg == 120)
        #expect(set.reps == 3)
    }

    @Test func 保存中に記録を二度押しても次のセットまでは記録しない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")
        // 後から足したセットには同じ値が入り、2度目の記録が通ってしまう状態になる。
        await viewModel.addSet(to: try #require(viewModel.exercises.first))

        await pressInOrder(
            { await viewModel.fillNextSet(weight: "120", reps: "5") },
            { await viewModel.recordNext() },
            { await viewModel.recordNext() }
        )

        #expect(viewModel.exercises.first?.completedSets.map(\.weightKg) == [120])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 表で打った値はほかの保存と重なっても捨てずに反映する() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let exercise = try #require(viewModel.exercises.first)

        await pressInOrder(
            { await viewModel.addSet(to: exercise) },
            { await viewModel.fillNextSet(weight: "80", reps: "5") },
            { await viewModel.recordNext() }
        )

        #expect(viewModel.exercises.first?.sets.count == 2)
        #expect(viewModel.exercises.first?.completedSets.map(\.weightKg) == [80])
    }

    @Test func ほかの保存中に押した記録も捨てない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")
        let exercise = try #require(viewModel.exercises.first)

        await pressInOrder(
            { await viewModel.addSet(to: exercise) },
            { await viewModel.recordNext() }
        )

        #expect(viewModel.exercises.first?.sets.count == 2)
        #expect(viewModel.exercises.first?.completedSets.map(\.weightKg) == [100])
    }

    @Test func 待つ間に記録されたセットの重量は空にできない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let planned = try nextSet(viewModel)
        let before = viewModel.revision

        await pressInOrder(
            { await viewModel.complete(planned, weightText: "100", repsText: "5") },
            { await viewModel.updateValues(planned, weightText: "", repsText: "8") }
        )

        let set = try #require(viewModel.exercises.first?.completedSets.first)
        #expect(set.weightKg == 100)
        #expect(set.reps == 5)
        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.revision == before + 1)
    }

    @Test func 待つ間に消したセットへ打った値は知らせずに捨てる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        let removed = try nextSet(viewModel)

        await pressInOrder(
            { await viewModel.remove(removed) },
            { await viewModel.updateValues(removed, weightText: "120", repsText: "3") }
        )

        let sets = try #require(viewModel.exercises.first?.sets)
        #expect(!sets.contains { $0.id == removed.id })
        #expect(sets.map(\.weightKg) == [100])
        #expect(sets.map(\.reps) == [5])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 表の回数を消すと未入力に戻り記録できなくなる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")
        #expect(viewModel.canRecordNext)

        await viewModel.fillNextSet(reps: "")

        #expect(try nextSet(viewModel).reps == nil)
        #expect(try nextSet(viewModel).weightKg == 100)
        #expect(viewModel.errorMessage == nil)
        #expect(!viewModel.canRecordNext)
    }

    @Test(arguments: [("0", 0.0), ("1000", 1000.0), (" 100 ", 100.0), ("142,5", 142.5)])
    func 表の重量は範囲の端まで入る(text: String, expected: Double) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.fillNextSet(weight: text)

        #expect(try nextSet(viewModel).weightKg == expected)
        #expect(viewModel.errorMessage == nil)
    }

    @Test(arguments: [("1", 1), ("999", 999)])
    func 表の回数は範囲の端まで入る(text: String, expected: Int) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.fillNextSet(reps: text)

        #expect(try nextSet(viewModel).reps == expected)
        #expect(viewModel.errorMessage == nil)
    }

    @Test(arguments: [
        ("1000.5", "8"), ("-5", "8"), ("nan", "8"), ("inf", "8"), ("1.2.3", "8"),
        ("120", "0"), ("120", "1000"), ("120", "2.5"), ("120", "x"),
    ])
    func 表におかしな値を打つと変えずに知らせて表示を戻す(weight: String, reps: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.fillNextSet(weight: "100", reps: "5")
        let before = viewModel.revision

        await viewModel.fillNextSet(weight: weight, reps: reps)

        #expect(try nextSet(viewModel).weightKg == 100)
        #expect(try nextSet(viewModel).reps == 5)
        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.revision == before + 1)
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

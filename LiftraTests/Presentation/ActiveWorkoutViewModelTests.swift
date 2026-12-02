import Foundation
import Testing
@testable import Liftra

@MainActor
struct ActiveWorkoutViewModelTests {
    private final class CallCounter {
        var count = 0
    }

    private func makeSUT(counter: CallCounter = CallCounter()) throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        let viewModel = ActiveWorkoutViewModel(
            dependencies: dependencies,
            languageCode: "ja",
            onExercisesChanged: { counter.count += 1 }
        )
        return (viewModel, dependencies)
    }

    /// 前回のトレーニングとして、ベンチプレスを 75×4、77.5×3 で記録して終える。
    private func recordPreviousWorkout(_ dependencies: AppDependencies) async throws {
        for (weight, reps) in [(75.0, 4), (77.5, 3)] {
            _ = try await dependencies.logSet.execute(
                exerciseID: Exercise.benchPress.id,
                input: .fixture(weightKg: weight, reps: reps)
            )
        }
        _ = try await dependencies.finishWorkout.execute()
    }

    @Test func 種目を追加すると前回の1セット目を自動入力する() async throws {
        let (viewModel, dependencies) = try makeSUT()
        try await recordPreviousWorkout(dependencies)
        await viewModel.load()

        await viewModel.addExercise(.benchPress)

        #expect(viewModel.activeExercise?.exerciseID == Exercise.benchPress.id)
        #expect(viewModel.weightText == "75")
        #expect(viewModel.repsText == "4")
        #expect(viewModel.previousRecords[Exercise.benchPress.id]?.sets.count == 2)
    }

    @Test func セットを完了すると記録し直前に挙げた値を次の入力に残す() async throws {
        let (viewModel, dependencies) = try makeSUT()
        try await recordPreviousWorkout(dependencies)
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = "80"

        await viewModel.completeSet()

        #expect(viewModel.workout?.completedSetCount == 1)
        #expect(viewModel.workout?.activeExercise?.completedSets.first?.source == .manual)
        #expect(viewModel.weightText == "80")
        #expect(viewModel.repsText == "4")
    }

    @Test func 前回記録もセットも無い種目に切り替えると入力欄を空にする() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = "80"
        viewModel.repsText = "5"
        await viewModel.completeSet()

        await viewModel.addExercise(.squat)

        #expect(viewModel.activeExercise?.exerciseID == Exercise.squat.id)
        #expect(viewModel.weightText.isEmpty)
        #expect(viewModel.repsText.isEmpty)
    }

    @Test func 同じ種目のまま読み直しても入力途中の値を上書きしない() async throws {
        let (viewModel, dependencies) = try makeSUT()
        try await recordPreviousWorkout(dependencies)
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = "82.5"

        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        #expect(viewModel.weightText == "82.5")
    }

    @Test func Siriで記録されたセットは読み直すと画面に反映される() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(source: .siri))
        await viewModel.load()

        #expect(viewModel.workout?.completedSetCount == 1)
        #expect(viewModel.workout?.activeExercise?.completedSets.last?.source == .siri)
    }

    @Test func 前回記録が無い種目は直前のセットの値を残す() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        viewModel.weightText = "100"
        viewModel.repsText = "5"

        await viewModel.completeSet()

        #expect(viewModel.weightText == "100")
        #expect(viewModel.repsText == "5")
    }

    @Test func 種目を選ぶと今の種目が切り替わる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addExercise(.squat)
        let bench = try #require(viewModel.workout?.exercises.first { $0.exerciseID == Exercise.benchPress.id })

        await viewModel.select(bench)

        #expect(viewModel.activeExercise?.id == bench.id)
        #expect(viewModel.workout?.exercises.count == 2)
    }

    @Test(arguments: [("abc", "4"), ("75", ""), ("", "")])
    func 数字でない入力は記録せずに知らせる(weight: String, reps: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = weight
        viewModel.repsText = reps

        await viewModel.completeSet()

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 種目が無いとセットを完了できない() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()

        await viewModel.completeSet()

        #expect(viewModel.errorMessage != nil)
    }

    @Test func 検索は表記揺れを吸収し同名が無いときだけ作成を出す() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()

        viewModel.searchText = "べんち"
        #expect(viewModel.searchResults.map(\.id) == [Exercise.benchPress.id])
        #expect(!viewModel.canCreateFromSearch)

        viewModel.searchText = "ケーブルフライ"
        #expect(viewModel.searchResults.isEmpty)
        #expect(viewModel.canCreateFromSearch)

        viewModel.searchText = ""
        #expect(viewModel.searchResults.count == 2)
        #expect(!viewModel.canCreateFromSearch)
    }

    @Test func 検索語から種目を作ってそのまま追加しSiriの語彙を更新する() async throws {
        let counter = CallCounter()
        let (viewModel, _) = try makeSUT(counter: counter)
        await viewModel.load()
        viewModel.searchText = "ケーブルフライ"

        await viewModel.createAndAddExercise()

        #expect(viewModel.activeExercise?.exerciseName == "ケーブルフライ")
        #expect(viewModel.catalog.count == 3)
        #expect(viewModel.searchText.isEmpty)
        #expect(counter.count == 1)
    }

    @Test func 取り消すと直前のセットが消える() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = "75"
        viewModel.repsText = "4"
        await viewModel.completeSet()
        await viewModel.completeSet()

        await viewModel.undoLastSet()

        #expect(viewModel.workout?.completedSetCount == 1)
    }

    @Test func 終了すると完了として保存し画面を閉じる合図を出す() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.weightText = "75"
        viewModel.repsText = "4"
        await viewModel.completeSet()

        await viewModel.finish()

        #expect(viewModel.isFinished)
        #expect(viewModel.workout?.status == .completed)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
    }
}

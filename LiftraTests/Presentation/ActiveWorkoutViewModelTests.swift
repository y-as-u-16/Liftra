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
            goals: InMemoryTrainingGoalRepository(),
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
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: weight, reps: reps))
        }
        _ = try await dependencies.finishWorkout.execute()
    }

    private func firstSet(_ viewModel: ActiveWorkoutViewModel) throws -> WorkoutSet {
        try #require(viewModel.exercises.first?.sets.first)
    }

    @Test func 種目を追加すると前回の1セット目の値で予定のセットが1つ置かれる() async throws {
        let (viewModel, dependencies) = try makeSUT()
        try await recordPreviousWorkout(dependencies)
        await viewModel.load()

        await viewModel.addExercise(.benchPress)

        let set = try firstSet(viewModel)
        #expect(set.weightKg == 75)
        #expect(set.reps == 4)
        #expect(set.completedAt == nil)
        await viewModel.addSet(to: viewModel.exercises[0])
        #expect(viewModel.previousSet(for: viewModel.exercises[0], at: 1)?.weightKg == 77.5)
    }

    @Test func 前回記録が無い種目は空の予定のセットが置かれる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()

        await viewModel.addExercise(.squat)

        let set = try firstSet(viewModel)
        #expect(set.weightKg == nil)
        #expect(set.reps == nil)
    }

    @Test func 予定のセットに入力した値で完了にできる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.complete(try firstSet(viewModel), weightText: "102,5", repsText: "5")

        let set = try firstSet(viewModel)
        #expect(set.weightKg == 102.5)
        #expect(set.reps == 5)
        #expect(set.completedAt != nil)
        #expect(set.source == .manual)
    }

    @Test(arguments: [("abc", "4"), ("75", ""), ("", "")])
    func 数字でない入力は完了にせず知らせる(weight: String, reps: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        await viewModel.complete(try firstSet(viewModel), weightText: weight, repsText: reps)

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 完了を外すと予定に戻る() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        await viewModel.complete(try firstSet(viewModel), weightText: "100", repsText: "5")

        await viewModel.uncomplete(try firstSet(viewModel))

        #expect(try firstSet(viewModel).completedAt == nil)
        #expect(try firstSet(viewModel).weightKg == 100)
    }

    @Test func セットの追加と削除とウォームアップの切り替え() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let exercise = try #require(viewModel.exercises.first)

        await viewModel.addSet(to: exercise)
        #expect(viewModel.exercises[0].sets.count == 2)

        await viewModel.setType(.warmup, of: try firstSet(viewModel))
        #expect(try firstSet(viewModel).setType == .warmup)

        await viewModel.remove(try firstSet(viewModel))
        #expect(viewModel.exercises[0].sets.count == 1)
    }

    @Test func 種目の並べ替えと削除() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addExercise(.squat)

        await viewModel.move(try #require(viewModel.exercises.last), by: -1)
        #expect(viewModel.exercises.map(\.exerciseID) == [Exercise.squat.id, Exercise.benchPress.id])

        await viewModel.remove(try #require(viewModel.exercises.first))
        #expect(viewModel.exercises.map(\.exerciseID) == [Exercise.benchPress.id])
    }

    @Test func ルーティンから始めると種目の候補をその日の部位で絞る() async throws {
        let (viewModel, dependencies) = try makeSUT()
        let routine = try await dependencies.saveRoutine.execute(.fixture(muscles: [.quadriceps], exercises: [(.squat, 2)]))
        _ = try await dependencies.startWorkoutFromRoutine.execute(routineID: routine.id)

        await viewModel.load()

        #expect(viewModel.targetMuscles == [.quadriceps])
        #expect(viewModel.searchResults.map(\.id) == [Exercise.squat.id])
        viewModel.showsAllExercises = true
        #expect(viewModel.searchResults.count == 2)
        viewModel.showsAllExercises = false
        viewModel.searchText = "べんち"
        #expect(viewModel.searchResults.map(\.id) == [Exercise.benchPress.id])
    }

    @Test func 追加シートで種目を作ってそのまま追加しSiriの語彙を更新する() async throws {
        let counter = CallCounter()
        let (viewModel, _) = try makeSUT(counter: counter)
        await viewModel.load()
        viewModel.searchText = "ケーブルフライ"
        #expect(viewModel.canCreateFromSearch)

        let failure = await viewModel.createAndChoose(name: "ケーブルフライ", equipment: .cable, targets: [])

        #expect(failure == nil)
        #expect(viewModel.exercises.first?.exerciseName == "ケーブルフライ")
        #expect(viewModel.catalog.first { $0.displayName(languageCode: "ja") == "ケーブルフライ" }?.equipment == .cable)
        #expect(viewModel.catalog.count == 3)
        #expect(viewModel.searchText.isEmpty)
        #expect(counter.count == 1)
    }

    @Test func Siriで記録されたセットは読み直すと画面に反映される() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(source: .siri))
        await viewModel.load()

        // Siri の記録は予定のセットを埋める（新しい行は増えない）。
        #expect(viewModel.exercises[0].sets.count == 1)
        #expect(try firstSet(viewModel).source == .siri)
    }

    @Test func 終了すると完了として保存しまとめを出してから閉じる合図を出す() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.complete(try firstSet(viewModel), weightText: "75", repsText: "4")

        await viewModel.finish()

        #expect(viewModel.workout?.status == .completed)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
        #expect(viewModel.summary?.setCount == 1)
        #expect(viewModel.summary?.totalVolumeKg == 300)
        #expect(!viewModel.isFinished)

        viewModel.closeSummary()

        #expect(viewModel.isFinished)
    }

    @Test func 前回を超えた種目がまとめに自己ベストとして出る() async throws {
        let (viewModel, dependencies) = try makeSUT()
        try await recordPreviousWorkout(dependencies)
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.complete(try firstSet(viewModel), weightText: "80", repsText: "4")

        await viewModel.finish()

        #expect(viewModel.summary?.records.map(\.exerciseID) == [Exercise.benchPress.id])
    }

    @Test func 何も記録せずに終えるとまとめを出さずに閉じる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        await viewModel.finish()

        #expect(viewModel.summary == nil)
        #expect(viewModel.isFinished)
    }
}

@MainActor
struct ActiveWorkoutEditingTests {
    private func makeSUT() throws -> ActiveWorkoutViewModel {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        return ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
    }

    @Test func 完了済みの行で直した値が保存される() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let set = try #require(viewModel.exercises.first?.sets.first)
        await viewModel.complete(set, weightText: "80", repsText: "5")

        await viewModel.updateValues(try #require(viewModel.exercises.first?.sets.first), weightText: "82.5", repsText: "5")
        await viewModel.load()

        #expect(viewModel.exercises.first?.sets.first?.weightKg == 82.5)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 予定の行に入力した値は完了前でも保存される() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)

        await viewModel.updateValues(try #require(viewModel.exercises.first?.sets.first), weightText: "100", repsText: "5")

        #expect(viewModel.exercises.first?.sets.first?.weightKg == 100)
        #expect(viewModel.exercises.first?.sets.first?.completedAt == nil)
    }

    @Test func 数字でない値や完了済みを空にする修正は保存せず表示を戻す合図を出す() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.squat)
        let set = try #require(viewModel.exercises.first?.sets.first)
        await viewModel.complete(set, weightText: "80", repsText: "5")
        let before = viewModel.revision

        await viewModel.updateValues(try #require(viewModel.exercises.first?.sets.first), weightText: "abc", repsText: "5")
        viewModel.errorMessage = nil
        await viewModel.updateValues(try #require(viewModel.exercises.first?.sets.first), weightText: "", repsText: "5")

        #expect(viewModel.revision == before + 2)
        #expect(viewModel.exercises.first?.sets.first?.weightKg == 80)
    }
}

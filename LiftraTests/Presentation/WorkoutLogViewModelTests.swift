import Foundation
import Testing
@testable import Liftra

@MainActor
struct WorkoutLogViewModelTests {
    private final class CallCounter {
        var count = 0
    }

    private func makeSUT(counter: CallCounter = CallCounter()) throws -> (WorkoutLogViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
        let viewModel = WorkoutLogViewModel(
            dependencies: dependencies,
            languageCode: "ja",
            onExercisesChanged: { counter.count += 1 }
        )
        return (viewModel, dependencies)
    }

    @Test func 記録が無いときは先頭の種目を選び入力欄は空のまま() async throws {
        let (viewModel, _) = try makeSUT()

        await viewModel.load()

        #expect(viewModel.selectedExerciseID == Exercise.benchPress.id)
        #expect(viewModel.weightText.isEmpty)
        #expect(viewModel.repsText.isEmpty)
    }

    @Test func 前回の記録から種目と重量と回数を自動入力する() async throws {
        let (viewModel, dependencies) = try makeSUT()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, weightKg: 102.5, reps: 5, source: .siri)

        await viewModel.load()

        #expect(viewModel.selectedExerciseID == Exercise.squat.id)
        #expect(viewModel.weightText == "102.5")
        #expect(viewModel.repsText == "5")
    }

    @Test func 種目を選んだ後に読み直しても選択を上書きしない() async throws {
        let (viewModel, dependencies) = try makeSUT()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, weightKg: 100, reps: 5, source: .siri)
        await viewModel.load()

        viewModel.selectedExerciseID = Exercise.benchPress.id
        await viewModel.load()

        #expect(viewModel.selectedExerciseID == Exercise.benchPress.id)
    }

    @Test func 手入力の記録は入力経路を手入力として保存する() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        viewModel.weightText = "75"
        viewModel.repsText = "4"

        await viewModel.logSet()

        #expect(viewModel.recentSets.count == 1)
        #expect(viewModel.recentSets.first?.source == .manual)
        #expect(viewModel.recentSets.first?.exerciseName == "ベンチプレス")
        #expect(viewModel.errorMessage == nil)
    }

    @Test(arguments: [("abc", "4"), ("75", ""), ("", "")])
    func 数字でない入力は保存せずに知らせる(weight: String, reps: String) async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        viewModel.weightText = weight
        viewModel.repsText = reps

        await viewModel.logSet()

        #expect(viewModel.recentSets.isEmpty)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 範囲外の重量はDomainの文言で知らせる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()
        viewModel.weightText = "2000"
        viewModel.repsText = "4"

        await viewModel.logSet()

        #expect(viewModel.recentSets.isEmpty)
        #expect(viewModel.errorMessage?.key == WorkoutError.invalidWeight.localizedStringResource.key)
    }

    @Test func Siriの語彙は初回の読み込みとカスタム種目の追加で更新する() async throws {
        let counter = CallCounter()
        let (viewModel, _) = try makeSUT(counter: counter)

        await viewModel.load()
        await viewModel.load()
        #expect(counter.count == 1)

        viewModel.customExerciseName = "ケーブルフライ"
        await viewModel.addCustomExercise()

        #expect(counter.count == 2)
        #expect(viewModel.customExerciseName.isEmpty)
        #expect(viewModel.exercises.count == 3)
    }
}

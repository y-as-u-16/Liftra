import Foundation
import Testing
@testable import Liftra

/// 記録画面で初心者が迷わないための振る舞い（Issue #80）。
@MainActor
struct WorkoutPlanningViewModelTests {
    private func makeSUT() throws -> ActiveWorkoutViewModel {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat, .deadlift]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        return ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
    }

    private func catalogEntry(_ viewModel: ActiveWorkoutViewModel, _ exercise: Exercise) throws -> Exercise {
        try #require(viewModel.catalog.first { $0.id == exercise.id })
    }

    @Test func 追加済みの種目が分かる() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        #expect(viewModel.isInWorkout(try catalogEntry(viewModel, .benchPress)))
        #expect(!viewModel.isInWorkout(try catalogEntry(viewModel, .squat)))
    }

    @Test func 種目を足しても記録パネルは未記録の種目に留まる() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addExercise(.squat)

        #expect(viewModel.workout?.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 入れ替え中に選ぶと元の種目と差し替わり普通の追加に戻る() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.replacingExerciseID = try #require(viewModel.exercises.first?.id)

        await viewModel.choose(try catalogEntry(viewModel, .deadlift))

        #expect(viewModel.exercises.map(\.exerciseName) == ["デッドリフト"])
        #expect(viewModel.replacingExerciseID == nil)
    }

    @Test func 入れ替え先に記録中のほかの種目は選べない() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addExercise(.squat)
        viewModel.replacingExerciseID = try #require(viewModel.exercises.first?.id)

        #expect(viewModel.isUnavailableForReplacement(try catalogEntry(viewModel, .squat)))
        #expect(!viewModel.isUnavailableForReplacement(try catalogEntry(viewModel, .deadlift)))
    }

    @Test func 重量か回数が空の間は記録できないと分かる() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        #expect(!viewModel.canRecordNext)

        await viewModel.fillNextSet(weight: "60")
        #expect(!viewModel.canRecordNext)

        await viewModel.fillNextSet(weight: "60", reps: "8")
        #expect(viewModel.canRecordNext)
    }

    @Test func セットの無い種目が残っていればすべて終わったとは言わない() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.complete(try #require(viewModel.workout?.nextSet?.set), weightText: "60", repsText: "8")
        await viewModel.addExercise(.squat)
        let squat = try #require(viewModel.exercises.first { $0.exerciseName == "スクワット" })
        await viewModel.remove(try #require(squat.sets.first))

        let late = Date.distantFuture
        guard case .noSets(let empty) = viewModel.barState(at: late) else {
            Issue.record("セットの無い種目を案内していない: \(viewModel.barState(at: late))")
            return
        }
        #expect(empty.exerciseName == "スクワット")
    }

    @Test func 新しい種目を作れなければ理由をフォームに返し記録画面にはアラートを出さない() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()

        let failure = await viewModel.createAndChoose(name: "  ", equipment: .cable, targets: [])

        #expect(failure != nil)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.exercises.isEmpty)
    }

    @Test func 入れ替え中に新しい種目を作るとそれが入れ替え先になる() async throws {
        let viewModel = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        viewModel.replacingExerciseID = try #require(viewModel.exercises.first?.id)

        let failure = await viewModel.createAndChoose(name: "ケーブルフライ", equipment: .cable, targets: [])

        #expect(failure == nil)
        #expect(viewModel.exercises.map(\.exerciseName) == ["ケーブルフライ"])
        #expect(viewModel.replacingExerciseID == nil)
    }
}

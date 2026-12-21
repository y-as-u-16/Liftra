import Foundation
import Testing
@testable import Liftra

/// 記録画面で足した種目の位置と知らせ（Issue #123）。
@MainActor
struct ExerciseAdditionViewModelTests {
    private let row = Exercise.fixture(masterKey: "row", ja: "ローイング", muscleGroup: .back)
    private let raise = Exercise.fixture(masterKey: "raise", ja: "サイドレイズ", muscleGroup: .shoulders)

    private func makeSUT() async throws -> ActiveWorkoutViewModel {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat, .deadlift, row, raise]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        return viewModel
    }

    /// ベンチプレス（1セット記録済み・1セット残り）→ スクワット。
    private func makeRecording() async throws -> ActiveWorkoutViewModel {
        let viewModel = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.addExercise(.squat)
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        await viewModel.complete(try #require(viewModel.workout?.nextSet?.set), weightText: "60", repsText: "8")
        _ = viewModel.takeAddition()
        return viewModel
    }

    private func names(_ viewModel: ActiveWorkoutViewModel) -> [String] {
        viewModel.exercises.map(\.exerciseName)
    }

    @Test func 記録中に続けて足すと今の種目の次に足した順で並ぶ() async throws {
        let viewModel = try await makeRecording()
        #expect(viewModel.exerciseBeforeAddition?.exerciseName == "ベンチプレス")

        await viewModel.addExercise(.deadlift)
        #expect(viewModel.exerciseBeforeAddition?.exerciseName == "デッドリフト")
        await viewModel.addExercise(row)

        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト", "ローイング", "スクワット"])
        #expect(viewModel.workout?.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 今の種目が変わったら足した種目の並びは引き継がない() async throws {
        let viewModel = try await makeRecording()
        await viewModel.addExercise(.deadlift)
        await viewModel.addExercise(row)
        let deadlift = try #require(viewModel.exercises.first { $0.exerciseName == "デッドリフト" })
        await viewModel.addSet(to: deadlift)

        await viewModel.addExercise(raise)

        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト", "サイドレイズ", "ローイング", "スクワット"])
    }

    @Test func 記録前の予定は足した順の末尾で位置の案内も出さない() async throws {
        let viewModel = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        #expect(viewModel.exerciseBeforeAddition == nil)
        await viewModel.addExercise(.squat)
        await viewModel.addExercise(.deadlift)

        #expect(names(viewModel) == ["ベンチプレス", "スクワット", "デッドリフト"])
    }

    @Test func 足した種目の知らせは位置を持ち1度だけ渡る() async throws {
        let viewModel = try await makeRecording()
        await viewModel.addExercise(.deadlift)

        let addition = try #require(viewModel.takeAddition())
        let added = try #require(viewModel.exercises.first { $0.exerciseName == "デッドリフト" })
        #expect(addition == ExerciseAddition(
            exerciseName: "デッドリフト", firstSetID: added.sets.first?.id, previousName: "ベンチプレス"
        ))
        #expect(viewModel.takeAddition() == nil)
    }

    @Test func 末尾に入るときは位置の案内を出さず知らせも末尾になる() async throws {
        let viewModel = try await makeRecording()
        await viewModel.remove(try #require(viewModel.exercises.last))
        #expect(viewModel.exerciseBeforeAddition == nil)

        await viewModel.addExercise(.deadlift)

        let addition = try #require(viewModel.takeAddition())
        #expect(addition.previousName == nil)
        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト"])
    }

    @Test func 今の種目を終えた直後に続けて足すと足した順に進む() async throws {
        let viewModel = try await makeRecording()
        await viewModel.complete(try #require(viewModel.workout?.nextSet?.set), weightText: "60", repsText: "8")

        await viewModel.addExercise(.deadlift)
        await viewModel.addExercise(row)

        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト", "ローイング", "スクワット"])
        #expect(viewModel.workout?.nextSet?.exerciseName == "デッドリフト")
    }

    @Test func 並べ替えに失敗したら成功と伝えない() async throws {
        let viewModel = try await makeRecording()
        let squat = try #require(viewModel.exercises.last)
        await viewModel.remove(squat)

        #expect(await !viewModel.moveToNext(squat))
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 追加済みの種目を選んだときと入れ替えでは足した知らせを出さない() async throws {
        let viewModel = try await makeRecording()
        await viewModel.addExercise(.squat)
        #expect(viewModel.takeAddition() == nil)

        viewModel.replacingExerciseID = viewModel.exercises.last?.id
        #expect(viewModel.exerciseBeforeAddition == nil)
        await viewModel.choose(.deadlift)
        #expect(viewModel.takeAddition() == nil)
        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト"])
    }

    @Test func カタログに無い種目を足せなくても並びと知らせは変わらない() async throws {
        let viewModel = try await makeRecording()

        await viewModel.addExercise(.fixture(ja: "存在しない種目"))

        #expect(viewModel.errorMessage != nil)
        #expect(names(viewModel) == ["ベンチプレス", "スクワット"])
        #expect(viewModel.takeAddition() == nil)
    }

    @Test func 次にやると最後に回すは保存され読み直しても残る() async throws {
        let viewModel = try await makeRecording()
        await viewModel.addExercise(.deadlift)
        let squat = try #require(viewModel.exercises.last)

        #expect(viewModel.canMoveToNext(squat))
        #expect(await viewModel.moveToNext(squat))
        await viewModel.reloadWorkout()
        #expect(names(viewModel) == ["ベンチプレス", "スクワット", "デッドリフト"])

        #expect(viewModel.canMoveToLast(squat))
        #expect(await viewModel.moveToLast(squat))
        await viewModel.reloadWorkout()
        #expect(names(viewModel) == ["ベンチプレス", "デッドリフト", "スクワット"])
    }
}

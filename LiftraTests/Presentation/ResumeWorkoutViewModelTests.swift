import Foundation
import Testing
@testable import Liftra

/// 「続きから記録」の入口（Issue #124）。
@MainActor
struct ResumeWorkoutViewModelTests {
    private static let row = Exercise.fixture(masterKey: "row", ja: "ローイング", muscleGroup: .back)

    private func makeDependencies(exercises: [Exercise] = [.squat]) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: exercises),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    private func finishOne(_ dependencies: AppDependencies) async throws -> Workout {
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        return try await dependencies.finishWorkout.execute()
    }

    @Test func まとめから続きに戻りもう一度終えるとまとめが新しくなる() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        await viewModel.load()
        await viewModel.finish()
        #expect(viewModel.summary?.setCount == 1)

        await viewModel.resumeFinished()

        #expect(viewModel.summary == nil)
        #expect(viewModel.isFinished == false)
        #expect(viewModel.workout?.isInProgress == true)
        #expect(viewModel.workout?.completedSetCount == 1)
        let exercise = try #require(viewModel.exercises.first)
        await viewModel.addSet(to: exercise)
        await viewModel.recordNext()
        await viewModel.finish()
        #expect(viewModel.summary?.setCount == 2)
    }

    @Test func 完了を押したあとは続きに戻らない() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        await viewModel.load()
        await viewModel.finish()
        viewModel.closeSummary()

        await viewModel.resumeFinished()

        #expect(viewModel.summary != nil)
        #expect(viewModel.workout?.status == .completed)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
    }

    @Test func 続きから始めた記録はセットを全部外しても破棄の前に確かめる() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        _ = try await dependencies.startWorkout.execute()
        await viewModel.load()
        #expect(viewModel.discardLosesRecords == false)

        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        await viewModel.load()
        #expect(viewModel.discardLosesRecords)

        await viewModel.finish()
        await viewModel.resumeFinished()
        let set = try #require(viewModel.exercises.first?.sets.first)
        await viewModel.uncomplete(set)
        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.discardLosesRecords)
    }

    /// #123 の順番（今の種目の次に入る・飛ばした種目には最後に戻る）が、続きからでも変わらないこと。
    @Test func 続きから始めたあとに足した種目は今の種目の次に入り飛ばした種目には最後に戻る() async throws {
        let dependencies = try makeDependencies(exercises: [.squat, .benchPress, .deadlift, Self.row])
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        for exercise in [Exercise.squat, .benchPress, .deadlift] {
            _ = try await dependencies.logSet.execute(exerciseID: exercise.id, input: .fixture())
        }
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        await viewModel.load()
        await viewModel.finish()
        await viewModel.resumeFinished()
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        await viewModel.addSet(to: viewModel.exercises[1])

        await viewModel.addExercise(Self.row)

        #expect(viewModel.exercises.map(\.exerciseName) == ["スクワット", "ベンチプレス", "ローイング", "デッドリフト"])
        #expect(viewModel.workout?.upcomingExercises.map(\.exerciseName) == ["ベンチプレス", "ローイング", "スクワット"])
    }

    @Test func 続きから始めてすぐに足した種目は末尾に入り次になる() async throws {
        let dependencies = try makeDependencies(exercises: [.squat, .benchPress, Self.row])
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        for exercise in [Exercise.squat, .benchPress, .squat] {
            _ = try await dependencies.logSet.execute(exerciseID: exercise.id, input: .fixture())
        }
        await viewModel.load()
        await viewModel.finish()
        await viewModel.resumeFinished()

        await viewModel.addExercise(Self.row)

        #expect(viewModel.exercises.map(\.exerciseName) == ["スクワット", "ベンチプレス", "ローイング"])
        #expect(viewModel.workout?.nextSet?.exerciseName == "ローイング")
    }

    @Test func まとめの間に別のトレーニングが始まっていたらまとめのまま理由を出す() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        await viewModel.load()
        await viewModel.finish()
        _ = try await dependencies.startWorkout.execute()

        await viewModel.resumeFinished()

        #expect(viewModel.summary != nil)
        #expect(viewModel.errorMessage == ErrorMessages.message(for: WorkoutError.anotherWorkoutInProgress))
    }

    @Test func 詳細の入口はいちばん新しい記録だけに出て再開すると実施中になる() async throws {
        let dependencies = try makeDependencies()
        let older = try await finishOne(dependencies)
        let newer = try await finishOne(dependencies)
        let olderDetail = WorkoutDetailViewModel(id: older.id, dependencies: dependencies)
        let newerDetail = WorkoutDetailViewModel(id: newer.id, dependencies: dependencies)
        await olderDetail.load()
        await newerDetail.load()

        #expect(olderDetail.canResume == false)
        #expect(newerDetail.canResume)
        #expect(await newerDetail.resume())
        #expect(try await dependencies.getActiveWorkout.execute()?.id == newer.id)
    }

    @Test func 詳細で再開できなければ理由を出して記録画面を開かせない() async throws {
        let dependencies = try makeDependencies()
        let finished = try await finishOne(dependencies)
        let detail = WorkoutDetailViewModel(id: finished.id, dependencies: dependencies)
        await detail.load()
        _ = try await dependencies.startWorkout.execute()

        #expect(await detail.resume() == false)
        #expect(detail.errorMessage == ErrorMessages.message(for: WorkoutError.anotherWorkoutInProgress))
    }
}

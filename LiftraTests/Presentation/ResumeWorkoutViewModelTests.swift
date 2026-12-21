import Foundation
import Testing
@testable import Liftra

/// 「続きから記録」の入口（Issue #124）。
@MainActor
struct ResumeWorkoutViewModelTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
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
        await viewModel.load()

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

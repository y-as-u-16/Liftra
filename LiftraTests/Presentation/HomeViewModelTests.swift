import Foundation
import Testing
@testable import Liftra

@MainActor
struct HomeViewModelTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock(start: Date()).now
        )
    }

    @Test func 読み込むと今週の集計と実施中と最近の結果がそろう() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()
        _ = try await dependencies.startWorkout.execute()
        let viewModel = HomeViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.summary?.workoutCount == 1)
        #expect(viewModel.activeWorkout != nil)
        #expect(viewModel.recentWorkouts.count == 1)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 実施中が無ければ開始し二度目は同じトレーニングを返す() async throws {
        let viewModel = HomeViewModel(dependencies: try makeDependencies())
        await viewModel.load()

        let first = try #require(await viewModel.startOrResume())
        let second = try #require(await viewModel.startOrResume())

        #expect(first.id == second.id)
        #expect(viewModel.activeWorkout?.id == first.id)
    }

    @Test func 分割法の次の日を出しその日から始めると予定のセットが並ぶ() async throws {
        let dependencies = try makeDependencies()
        let chest = try await dependencies.saveRoutine.execute(.fixture(name: "胸", exercises: [(.benchPress, 3)]))
        let legs = try await dependencies.saveRoutine.execute(.fixture(name: "脚", muscles: [.quadriceps], exercises: [(.squat, 2)]))
        let viewModel = HomeViewModel(dependencies: dependencies)
        await viewModel.load()
        #expect(viewModel.nextRoutine?.id == chest.id)

        let started = try #require(await viewModel.start(chest))
        #expect(started.routineID == chest.id)
        #expect(started.exercises.first?.sets.count == 3)
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()
        await viewModel.load()

        #expect(viewModel.routines.map(\.name) == ["胸", "脚"])
        #expect(viewModel.nextRoutine?.id == legs.id)
    }

    @Test func Siriで終了された後に押すと手元の古い値ではなく新しく開始する() async throws {
        let dependencies = try makeDependencies()
        let viewModel = HomeViewModel(dependencies: dependencies)
        let first = try #require(await viewModel.startOrResume())
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()

        let second = try #require(await viewModel.startOrResume())

        #expect(second.id != first.id)
        #expect(second.isInProgress)
    }

    @Test func Siriなど別の経路で開始済みならそれを再開する() async throws {
        let dependencies = try makeDependencies()
        let viewModel = HomeViewModel(dependencies: dependencies)
        await viewModel.load()
        let startedBySiri = try await dependencies.startWorkout.execute()

        let resumed = await viewModel.startOrResume()

        #expect(resumed?.id == startedBySiri.id)
        #expect(viewModel.errorMessage == nil)
    }
}

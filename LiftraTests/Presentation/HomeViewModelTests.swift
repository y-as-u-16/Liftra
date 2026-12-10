import Foundation
import Testing
@testable import Liftra

@MainActor
struct HomeViewModelTests {
    private let goals = InMemoryTrainingGoalRepository()

    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: goals,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock(start: Date()).now
        )
    }

    @Test func メニューが無ければほかの始め方を出さずメニューがあれば出す() async throws {
        let dependencies = try makeDependencies()
        let viewModel = HomeViewModel(dependencies: dependencies)
        await viewModel.load()
        #expect(!viewModel.hasOtherWaysToStart)

        _ = try await dependencies.saveRoutine.execute(.fixture(exercises: [(.benchPress, 3)]))
        await viewModel.load()

        #expect(viewModel.hasOtherWaysToStart)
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

    @Test func ホームの筋肉マップは期間を延ばすと同じ記録でも週あたりが減る() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()
        let viewModel = HomeViewModel(dependencies: dependencies)
        await viewModel.load()
        #expect(viewModel.muscleMap?.period == .default)
        let lastMonth = try #require(viewModel.muscleMap?.setsPerWeek[.midChest])

        await viewModel.setMuscleMapPeriod(.oneYear)

        #expect(viewModel.muscleMap?.period == .oneYear)
        #expect(try #require(viewModel.muscleMap?.setsPerWeek[.midChest]) < lastMonth)
        #expect(await goals.muscleMapPeriod() == .oneYear)
    }

    @Test func ホームの筋肉マップの目安を変えると保存して出し直す() async throws {
        let viewModel = HomeViewModel(dependencies: try makeDependencies())
        await viewModel.load()

        await viewModel.setWeeklySetTarget(6)

        #expect(viewModel.muscleMap?.weeklySetTarget == 6)
        #expect(await goals.weeklySetTarget() == 6)
    }

    @Test func ホームの次のメニューは回す順番と記録から決まる() async throws {
        let dependencies = try makeDependencies()
        let upperA = try await dependencies.saveRoutine.execute(.fixture(name: "上半身A"))
        let lower = try await dependencies.saveRoutine.execute(.fixture(name: "下半身", exercises: [(.squat, 3)]))
        let upperB = try await dependencies.saveRoutine.execute(.fixture(name: "上半身B"))
        try await dependencies.saveRotation.execute([upperA.id, lower.id, upperB.id, lower.id])
        for routine in [upperA, lower] {
            _ = try await dependencies.startWorkoutFromRoutine.execute(routineID: routine.id)
            _ = try await dependencies.logSet.execute(exerciseID: routine.exercises[0].exerciseID, input: .fixture())
            _ = try await dependencies.finishWorkout.execute()
        }
        let viewModel = HomeViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.split.rotation.map(\.name) == ["上半身A", "下半身", "上半身B", "下半身"])
        #expect(viewModel.split.nextIndex == 2)
        #expect(viewModel.nextRoutine?.id == upperB.id)
        #expect(viewModel.routines.count == 3)
    }

    @Test func 週の目標は分割の数とは別に決められる() async throws {
        let viewModel = HomeViewModel(dependencies: try makeDependencies())
        await viewModel.load()
        #expect(viewModel.summary?.goal == WeeklySummary.defaultGoal)

        await viewModel.setWeeklyGoal(4)

        #expect(viewModel.summary?.goal == 4)
        #expect(await goals.weeklyGoal() == 4)
    }

    @Test(arguments: [(0, 1), (8, 7)])
    func 週の目標は1回から7回に収める(input: Int, expected: Int) async throws {
        let viewModel = HomeViewModel(dependencies: try makeDependencies())

        await viewModel.setWeeklyGoal(input)

        #expect(viewModel.summary?.goal == expected)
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

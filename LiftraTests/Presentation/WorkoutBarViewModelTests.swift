import Foundation
import Testing
@testable import Liftra

/// トレーニング中画面の下部バー（docs/ui-spec-phase4.md 5章、Issue #21）。
@MainActor
struct WorkoutBarViewModelTests {
    private func makeSUT() async throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        return (viewModel, dependencies)
    }

    private func nextSet(_ viewModel: ActiveWorkoutViewModel) throws -> WorkoutSet {
        guard case .next(let next) = viewModel.barState(at: FixedClock.date) else {
            Issue.record("次のセットの状態ではない: \(viewModel.barState(at: FixedClock.date))")
            throw CancellationError()
        }
        return next.set
    }

    @Test func 種目が無いときは空の状態になる() async throws {
        let (viewModel, _) = try await makeSUT()

        #expect(viewModel.barState(at: FixedClock.date) == .empty)
    }

    @Test func 予定のセットがあると次のセットの状態になる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)

        let set = try nextSet(viewModel)

        #expect(set.id == viewModel.exercises[0].sets[0].id)
    }

    @Test func 重量は2_5kgずつ回数は1ずつ変えられる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)

        await viewModel.adjustNextWeight(by: 1)
        await viewModel.adjustNextWeight(by: 1)
        await viewModel.adjustNextReps(by: 1)

        let set = try nextSet(viewModel)
        #expect(set.weightKg == 5)
        #expect(set.reps == 1)
    }

    @Test func 重量は0kgより下にも回数は1回より下にもならない() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.adjustNextReps(by: 3)

        await viewModel.adjustNextWeight(by: -1)
        await viewModel.adjustNextReps(by: -5)

        let set = try nextSet(viewModel)
        #expect(set.weightKg == 0)
        #expect(set.reps == 1)
    }

    @Test func 記録すると次のセットが完了して休憩の状態になる() async throws {
        let (viewModel, dependencies) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.adjustNextWeight(by: 24)
        await viewModel.adjustNextReps(by: 8)

        await viewModel.recordNext()

        let completed = try #require(viewModel.exercises[0].completedSets.first)
        #expect(completed.weightKg == 60)
        #expect(completed.reps == 8)
        let rest = try #require(viewModel.workout?.rest)
        #expect(viewModel.barState(at: rest.startedAt) == .rest(rest))
        _ = dependencies
    }

    @Test func 重量が空のままでは記録せず入力を促す() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.squat)
        await viewModel.adjustNextReps(by: 5)

        await viewModel.recordNext()

        #expect(viewModel.exercises[0].completedSets.isEmpty)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 予定のセットがすべて終わると全完了の状態になる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.adjustNextWeight(by: 24)
        await viewModel.adjustNextReps(by: 8)
        await viewModel.recordNext()
        let rest = try #require(viewModel.workout?.rest)

        #expect(viewModel.barState(at: rest.endsAt.addingTimeInterval(1)) == .allDone)
    }

    @Test func 全完了から今の種目にセットを足せる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.adjustNextWeight(by: 24)
        await viewModel.adjustNextReps(by: 8)
        await viewModel.recordNext()

        await viewModel.addSetToActiveExercise()

        #expect(viewModel.exercises[0].sets.count == 2)
        #expect(viewModel.exercises[0].sets[1].weightKg == 60)
    }

    @Test func 前回の列はウォームアップ同士と本番同士で並べる() async throws {
        let (viewModel, dependencies) = try await makeSUT()
        _ = try await dependencies.logSet.execute(
            exerciseID: Exercise.benchPress.id,
            input: SetInput(weightKg: 40, reps: 10, setType: .warmup, source: .manual)
        )
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: 75, reps: 5))
        _ = try await dependencies.finishWorkout.execute()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)

        let exercise = viewModel.exercises[0]
        #expect(viewModel.previousSet(for: exercise, at: 0)?.weightKg == 75)

        await viewModel.setType(.warmup, of: exercise.sets[0])
        #expect(viewModel.previousSet(for: viewModel.exercises[0], at: 0)?.weightKg == 40)
    }
}

import Foundation
import Testing
@testable import Liftra

/// トレーニング中画面の下部バー（docs/ui-spec-phase4.md 5章、Issue #21）。
@MainActor
struct WorkoutBarViewModelTests {
    private func makeSUT() async throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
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

    @Test func 休憩が終わり残りのセットがあれば次のセットの状態に戻る() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.addSetToActiveExercise()
        await viewModel.fillNextSet(weight: "60", reps: "8")
        await viewModel.recordNext()
        let rest = try #require(viewModel.workout?.rest)

        guard case .next(let next) = viewModel.barState(at: rest.endsAt) else {
            Issue.record("次のセットの状態ではない")
            return
        }
        #expect(next.set.id == viewModel.exercises[0].sets[1].id)
    }

    @Test func 記録すると次のセットが完了して休憩の状態になる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.fillNextSet(weight: "60", reps: "8")

        await viewModel.recordNext()

        let completed = try #require(viewModel.exercises[0].completedSets.first)
        #expect(completed.weightKg == 60)
        #expect(completed.reps == 8)
        let rest = try #require(viewModel.workout?.rest)
        #expect(viewModel.barState(at: rest.startedAt) == .rest(rest))
    }

    @Test(arguments: [true, false])
    func 重量か回数が空のままでは記録せず入力を促す(weightIsEmpty: Bool) async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.squat)
        if weightIsEmpty {
            await viewModel.fillNextSet(reps: "5")
        } else {
            await viewModel.fillNextSet(weight: "10")
        }
        let planned = try #require(viewModel.workout?.nextSet?.set)
        #expect(planned.weightKg == (weightIsEmpty ? nil : 10))
        #expect(planned.reps == (weightIsEmpty ? 5 : nil))

        await viewModel.recordNext()

        #expect(viewModel.exercises[0].completedSets.isEmpty)
        #expect(viewModel.errorMessage == "Enter the weight and reps as numbers.")
    }

    @Test func 予定のセットがすべて終わると全完了の状態になる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.fillNextSet(weight: "60", reps: "8")
        await viewModel.recordNext()
        let rest = try #require(viewModel.workout?.rest)

        #expect(viewModel.barState(at: rest.endsAt.addingTimeInterval(1)) == .allDone)
    }

    @Test func 全完了から今の種目にセットを足せる() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)
        await viewModel.fillNextSet(weight: "60", reps: "8")
        await viewModel.recordNext()

        await viewModel.addSetToActiveExercise()

        #expect(viewModel.exercises[0].sets.count == 2)
        #expect(viewModel.exercises[0].sets[1].weightKg == 60)
    }

    @Test func 下部バーには次のセットの前回の値を出す() async throws {
        let (viewModel, dependencies) = try await makeSUT()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: 70, reps: 8))
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: 75, reps: 5))
        _ = try await dependencies.finishWorkout.execute()
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addSetToActiveExercise()

        #expect(viewModel.previousOfNextSet?.weightKg == 70)
        await viewModel.recordNext()
        await viewModel.skipRest()
        #expect(viewModel.previousOfNextSet?.weightKg == 75)
    }

    @Test func 前回の記録が無ければ下部バーに前回を出さない() async throws {
        let (viewModel, _) = try await makeSUT()
        await viewModel.addExercise(.benchPress)

        #expect(viewModel.previousOfNextSet == nil)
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

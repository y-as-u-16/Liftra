import Foundation
import Testing
@testable import Liftra

/// 記録画面の「種目を選ぶ」（Issue #145）。
@MainActor
struct ExerciseChoiceViewModelTests {
    private func makeSUT(setCount: Int = 2) async throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat, .deadlift]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        for exercise in [Exercise.benchPress, .squat, .deadlift] {
            await viewModel.addExercise(exercise)
            let added = try #require(viewModel.exercises.last)
            for _ in 1..<setCount { await viewModel.addSet(to: added) }
        }
        await viewModel.select(try #require(viewModel.exercises.first))
        return (viewModel, dependencies)
    }

    private func recordNext(_ viewModel: ActiveWorkoutViewModel) async {
        await viewModel.fillNextSet(weight: "60", reps: "8")
        await viewModel.recordNext()
    }

    @Test func 選んだ種目が次に記録する種目になり保存される() async throws {
        let (viewModel, dependencies) = try await makeSUT()

        #expect(await viewModel.select(viewModel.exercises[2]))

        #expect(viewModel.workout?.nextSet?.exerciseName == "デッドリフト")
        #expect(try await dependencies.getActiveWorkout.execute()?.activeExercise?.exerciseID == Exercise.deadlift.id)
        #expect(viewModel.exercises.map(\.exerciseName) == ["ベンチプレス", "スクワット", "デッドリフト"])
    }

    @Test func 休憩中に選んでも休憩は続く() async throws {
        let (viewModel, _) = try await makeSUT()
        await recordNext(viewModel)
        let rest = try #require(viewModel.workout?.rest)

        await viewModel.select(viewModel.exercises[1])

        #expect(viewModel.workout?.rest == rest)
        #expect(viewModel.workout?.nextSet?.exerciseName == "スクワット")
    }

    // yield で保存中を待つと、遅い CI では保存が先に終わって見逃し、待ち続ける。Task.immediate は最初の中断まで同期で進む。
    @available(iOS 26.0, *)
    @Test func 保存の途中に選んでも捨てられない() async throws {
        let (viewModel, _) = try await makeSUT()
        let bench = viewModel.exercises[0]
        let deadlift = viewModel.exercises[2]

        let adding = Task.immediate { await viewModel.addSet(to: bench) }
        try #require(viewModel.isBusy)
        let selected = await viewModel.select(deadlift)
        await adding.value

        #expect(selected)
        #expect(viewModel.exercises[0].sets.count == 3)
        #expect(viewModel.workout?.activeExerciseID == deadlift.id)
    }

    @Test func セットの無い種目を選ぶと予定のセットが1つ入って今の種目になる() async throws {
        let (viewModel, _) = try await makeSUT(setCount: 1)
        await viewModel.remove(viewModel.exercises[1].sets[0])

        #expect(await viewModel.select(viewModel.exercises[1]))

        #expect(viewModel.exercises[1].sets.count == 1)
        #expect(viewModel.workout?.nextSet?.exerciseName == "スクワット")
    }

    @Test func 消えた種目を選ぶと理由を出し今の種目は変わらない() async throws {
        let (viewModel, _) = try await makeSUT()
        let removed = viewModel.exercises[1]
        await viewModel.remove(removed)
        let active = viewModel.workout?.activeExerciseID

        #expect(await viewModel.select(removed) == false)

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.workout?.activeExerciseID == active)
    }

    @Test func 今の種目を終えて別の種目が次に来たときだけ次の種目と伝える() async throws {
        let (viewModel, _) = try await makeSUT(setCount: 1)
        #expect(viewModel.isNextAnotherExercise == false)

        await recordNext(viewModel)
        #expect(viewModel.isNextAnotherExercise)

        await viewModel.select(viewModel.exercises[2])
        #expect(viewModel.isNextAnotherExercise == false)
    }

    @Test func まとめから続きに戻ると残していた種目と今の種目が戻る() async throws {
        let (viewModel, dependencies) = try await makeSUT()
        await recordNext(viewModel)
        await viewModel.select(viewModel.exercises[2])
        let before = viewModel.exercises
        await viewModel.finish()
        #expect(viewModel.workout?.exercises.count == 1)

        await viewModel.resumeFinished()

        #expect(viewModel.exercises == before)
        #expect(viewModel.workout?.nextSet?.exerciseName == "デッドリフト")
        let stored = try #require(try await dependencies.getActiveWorkout.execute())
        #expect(stored.orderedExercises == before)
        await viewModel.finish()
        #expect(viewModel.summary?.setCount == 1)
    }

    @Test func まとめの外から続きを始めると残していた種目は戻らない() async throws {
        let (viewModel, dependencies) = try await makeSUT()
        await recordNext(viewModel)
        await viewModel.finish()
        let id = try #require(viewModel.workout?.id)

        let resumed = try await dependencies.resumeWorkout.execute(id: id)

        #expect(resumed.exercises.map(\.exerciseName) == ["ベンチプレス"])
    }

    @Test func 推定1RMは挙げた重さが分かる種目の本番セットにだけ出す() async throws {
        let bodyweight = Exercise.fixture(masterKey: "pull_up", ja: "懸垂", equipment: .bodyweight)
        let assisted = Exercise.fixture(masterKey: "assisted_pull_up", ja: "アシスト懸垂", trackingType: .assistedWeightAndReps)
        let repsOnly = Exercise.fixture(masterKey: "burpee", ja: "バーピー", trackingType: .repsOnly)
        let timed = Exercise.fixture(masterKey: "plank", ja: "プランク", trackingType: .duration)
        let all = [Exercise.benchPress, bodyweight, assisted, repsOnly, timed]
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: all),
            languageCode: "ja",
            now: SteppingClock().now
        )
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        for exercise in all { await viewModel.addExercise(exercise) }

        #expect(viewModel.exercises.map { viewModel.showsEstimate(of: $0.sets[0], in: $0) } == [true, false, false, false, false])
        var warmup = viewModel.exercises[0].sets[0]
        warmup.setType = .warmup
        #expect(viewModel.showsEstimate(of: warmup, in: viewModel.exercises[0]) == false)
    }
}

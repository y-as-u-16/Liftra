import Foundation
import Testing
@testable import Liftra

/// 休憩タイマーは使う人だけがオンにする（Issue #56）。
struct RestTimerSettingTests {
    private func makeDependencies(restTimerEnabled: Bool? = nil) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: restTimerEnabled),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    @Test func 設定していなければ休憩タイマーはオフ() async throws {
        let dependencies = try makeDependencies()

        #expect(await dependencies.getRestTimerEnabled.execute() == false)
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)
    }

    @Test func オフならSiriでも表でもセットを記録して休憩を始めない() async throws {
        let dependencies = try makeDependencies(restTimerEnabled: false)

        let logged = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture(source: .siri))
        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)

        _ = try await dependencies.logCurrentExerciseSet.execute(input: .fixture())
        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)

        _ = try await dependencies.repeatLastSet.execute(source: .siri)
        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)

        let added = try await dependencies.editWorkout.execute(.addSet(workoutExerciseID: logged.workoutExerciseID))
        let planned = try #require(added.exercises.first?.sets.first { $0.completedAt == nil })
        let completed = try await dependencies.editWorkout.execute(
            .completeSet(setID: planned.id, weightKg: 80, reps: 5, source: .manual)
        )
        #expect(completed.rest == nil)
        #expect(completed.completedSetCount == 4)
    }

    @Test func オンにすると記録で休憩が始まる() async throws {
        let dependencies = try makeDependencies()

        await dependencies.setRestTimerEnabled.execute(true)
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        #expect(await dependencies.getRestTimerEnabled.execute())
        #expect(try await dependencies.getActiveWorkout.execute()?.rest != nil)
    }

    @Test func オフでも自分で始めた休憩は休憩に触れない操作では消えない() async throws {
        let dependencies = try makeDependencies(restTimerEnabled: false)
        let logged = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let started = try await dependencies.restTimer.start()

        let changed = try await dependencies.editWorkout.execute(.setType(setID: logged.set.id, type: .failure))

        #expect(changed.rest == started.rest)
        #expect(changed.rest != nil)
    }
}

@MainActor
struct SettingsViewModelTests {
    @Test func 休憩タイマーの切り替えは保存され次に開いても残る() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: []),
            languageCode: "ja"
        )
        let viewModel = SettingsViewModel(dependencies: dependencies)
        await viewModel.load()
        #expect(!viewModel.isRestTimerEnabled)

        await viewModel.setRestTimerEnabled(true)

        let reopened = SettingsViewModel(dependencies: dependencies)
        await reopened.load()
        #expect(reopened.isRestTimerEnabled)
    }
}

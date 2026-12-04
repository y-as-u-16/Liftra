import Foundation
import Testing
@testable import Liftra

/// 記録したセットも残さずにトレーニングをやめる（Issue #57）。
struct DiscardWorkoutTests {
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

    @Test func 破棄すると記録したセットも履歴に残らず実施中も無くなる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        try await dependencies.discardWorkout.execute()

        #expect(try await dependencies.getActiveWorkout.execute() == nil)
        #expect(try await dependencies.getRecentWorkouts.execute(limit: 10).isEmpty)
        #expect(try await dependencies.getWeeklySummary.execute().workoutCount == 0)
    }

    @Test func 破棄した後は新しいトレーニングを始められる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.startWorkout.execute()
        try await dependencies.discardWorkout.execute()

        let started = try await dependencies.startWorkout.execute()

        #expect(started.isInProgress)
    }

    @Test func 実施中が無ければ破棄できない() async throws {
        let dependencies = try makeDependencies()

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await dependencies.discardWorkout.execute()
        }
    }

    @Test func 破棄したトレーニングは中止になり中身を持たない() throws {
        let workout = try Workout.start(name: "胸", at: FixedClock.date)
            .loggingSet(.fixture(), for: .squat, languageCode: "ja", at: FixedClock.date).0

        let discarded = try workout.discarded(at: FixedClock.date.addingTimeInterval(60))

        #expect(discarded.status == .cancelled)
        #expect(discarded.exercises.isEmpty)
        #expect(discarded.rest == nil)
        #expect(discarded.finishedAt == FixedClock.date.addingTimeInterval(60))
        #expect(throws: WorkoutError.noActiveWorkout) { try discarded.discarded(at: FixedClock.date) }
    }

    @Test @MainActor func 画面から破棄すると閉じる() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()

        await viewModel.discard()

        #expect(viewModel.isFinished)
        #expect(viewModel.workout == nil)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
    }
}

struct DiscardWorkoutSideEffectTests {
    @Test func 休憩中に破棄すると休憩の通知も取り消す() async throws {
        let scheduler = RecordingScheduler()
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            now: SteppingClock().now,
            onActiveWorkoutChanged: { await RestTimerNotifications(scheduler: scheduler, now: { FixedClock.date }).sync($0) }
        )
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        try await dependencies.discardWorkout.execute()

        #expect(scheduler.recorded.last == .cancel)
    }

    @Test func 破棄したトレーニングは前回の記録や繰り返しや集計に混ざらない() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture(weightKg: 100, reps: 5))
        let kept = try await dependencies.finishWorkout.execute()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture(weightKg: 20, reps: 1))
        try await dependencies.discardWorkout.execute()

        #expect(try await dependencies.getRecentWorkouts.execute(limit: 10).map(\.id) == [kept.id])
        let previous = try #require(try await dependencies.getPreviousRecord.execute(exerciseID: Exercise.squat.id))
        #expect(previous.workoutDate == kept.startedAt)
        #expect(previous.sets.map(\.weightKg) == [100])
        let repeated = try await dependencies.repeatLastSet.execute(source: .siri)
        #expect(repeated.set.weightKg == 100)
        #expect(try await dependencies.getWeeklySummary.execute().workoutCount == 1)
    }
}

struct RestTimerSettingStorageTests {
    @Test func 休憩タイマーの設定は端末に保存され作り直しても読める() async {
        let suiteName = "RestTimerSettingStorageTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isRestTimerEnabled() == nil)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveRestTimerEnabled(true)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isRestTimerEnabled() == true)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveRestTimerEnabled(false)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isRestTimerEnabled() == false)
    }
}

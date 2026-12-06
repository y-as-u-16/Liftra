import Foundation
import Testing
@testable import Liftra

/// ロック中などで書き出せなかったトレーニングを、あとで送り直す（Issue #65）。
struct HealthRetryTests {
    private func makeDependencies(
        health: InMemoryHealthDataRepository,
        goals: InMemoryTrainingGoalRepository
    ) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: goals,
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            health: health,
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    private func finishWithFailedExport() async throws -> (AppDependencies, InMemoryHealthDataRepository, InMemoryTrainingGoalRepository, Workout) {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let goals = InMemoryTrainingGoalRepository(healthExportEnabled: true)
        let dependencies = try makeDependencies(health: health, goals: goals)
        health.failSaves(with: HealthTestError())
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let finished = try await dependencies.finishWorkout.execute()
        return (dependencies, health, goals, finished)
    }

    @Test func 書き出せなかったトレーニングは控えに残し次に開いたとき送り直す() async throws {
        let (dependencies, health, goals, finished) = try await finishWithFailedExport()
        #expect(await goals.pendingHealthExportIDs() == [finished.id])

        health.failSaves(with: nil)
        let exported = await dependencies.retryHealthExports.execute()

        #expect(exported == 1)
        #expect(health.savedWorkouts.map(\.id) == [finished.id])
        #expect(await goals.pendingHealthExportIDs().isEmpty)
    }

    @Test func まだ書けなければ控えに残したままにする() async throws {
        let (dependencies, health, goals, finished) = try await finishWithFailedExport()

        #expect(await dependencies.retryHealthExports.execute() == 0)

        #expect(health.savedWorkouts.isEmpty)
        #expect(await goals.pendingHealthExportIDs() == [finished.id])
    }

    @Test func オフにしている間は送らず控えも消さない() async throws {
        let (dependencies, health, goals, finished) = try await finishWithFailedExport()
        health.failSaves(with: nil)
        _ = try await dependencies.setHealthExportEnabled.execute(false)

        #expect(await dependencies.retryHealthExports.execute() == 0)

        #expect(health.savedWorkouts.isEmpty)
        #expect(await goals.pendingHealthExportIDs() == [finished.id])
    }

    @Test func 削除したトレーニングは送らずに控えから外す() async throws {
        let (dependencies, health, goals, finished) = try await finishWithFailedExport()
        health.failSaves(with: nil)
        _ = try await dependencies.deleteWorkout.execute(id: finished.id)

        #expect(await dependencies.retryHealthExports.execute() == 0)

        #expect(health.savedWorkouts.isEmpty)
        #expect(await goals.pendingHealthExportIDs().isEmpty)
    }

    @Test func 同じトレーニングを2回送っても1件だけになる() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let goals = InMemoryTrainingGoalRepository(healthExportEnabled: true)
        let dependencies = try makeDependencies(health: health, goals: goals)
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let finished = try await dependencies.finishWorkout.execute()
        await goals.savePendingHealthExportIDs([finished.id])

        _ = await dependencies.retryHealthExports.execute()

        #expect(health.savedWorkouts.map(\.id) == [finished.id])
    }
}

/// ヘルスケアに書く時間帯（Issue #65）。
struct HealthExportIntervalTests {
    @Test func ふつうは開始から終了までを書く() throws {
        let workout = Workout.fixture(finished: true)
        let interval = try #require(workout.healthExportInterval)

        #expect(interval.start == workout.startedAt)
        #expect(interval.end == workout.finishedAt)
    }

    @Test func 終了を押し忘れても最後のセットから10分で切る() throws {
        let unfinished = Workout.fixture()
        let lastSet = try #require(unfinished.lastCompletedSet?.set.completedAt)
        let workout = try unfinished.finished(at: lastSet.addingTimeInterval(15 * 60 * 60))

        let interval = try #require(workout.healthExportInterval)

        #expect(interval.end == lastSet.addingTimeInterval(Workout.healthExportGraceAfterLastSet))
    }

    @Test func 終えていなければ書かない() {
        #expect(Workout.fixture().healthExportInterval == nil)
    }
}

struct HealthExportStorageTests {
    @Test func 書き出しの設定と送り直しの控えは次に起動しても残る() async {
        let suiteName = "HealthExportStorageTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let ids = [UUID(), UUID()]

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isHealthExportEnabled() == nil)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).pendingHealthExportIDs().isEmpty)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveHealthExportEnabled(true)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).savePendingHealthExportIDs(ids)

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isHealthExportEnabled() == true)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).pendingHealthExportIDs() == ids)

        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveHealthExportEnabled(false)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isHealthExportEnabled() == false)
    }
}

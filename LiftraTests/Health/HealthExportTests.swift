import Foundation
import Testing
@testable import Liftra

/// 終えたトレーニングをヘルスケアへ書き出す（Issue #65）。
struct HealthExportTests {
    private func makeDependencies(
        health: InMemoryHealthDataRepository,
        goals: InMemoryTrainingGoalRepository = InMemoryTrainingGoalRepository()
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

    private func finishWorkoutWithOneSet(_ dependencies: AppDependencies) async throws -> Workout {
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        return try await dependencies.finishWorkout.execute()
    }

    @Test func 設定していなければオフで終えても書き出さない() async throws {
        let health = InMemoryHealthDataRepository()
        let dependencies = try makeDependencies(health: health)

        #expect(await dependencies.getHealthExportEnabled.execute() == false)
        _ = try await finishWorkoutWithOneSet(dependencies)

        #expect(health.savedWorkouts.isEmpty)
        #expect(health.requestCount == 0)
    }

    @Test func オンにすると許可を求め終えたトレーニングを1件だけ書き出す() async throws {
        let health = InMemoryHealthDataRepository()
        let dependencies = try makeDependencies(health: health)

        #expect(try await dependencies.setHealthExportEnabled.execute(true) == true)
        #expect(health.requestCount == 1)
        let finished = try await finishWorkoutWithOneSet(dependencies)

        #expect(health.savedWorkouts.map(\.id) == [finished.id])
        #expect(health.savedWorkouts.first?.finishedAt == finished.finishedAt)
        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await dependencies.finishWorkout.execute()
        }
        #expect(health.savedWorkouts.count == 1)
    }

    @Test func 書き込みを許可されなければオンにならない() async throws {
        let health = InMemoryHealthDataRepository(grantsSave: false)
        let goals = InMemoryTrainingGoalRepository()
        let dependencies = try makeDependencies(health: health, goals: goals)

        #expect(try await dependencies.setHealthExportEnabled.execute(true) == false)

        #expect(await goals.isHealthExportEnabled() == false)
        _ = try await finishWorkoutWithOneSet(dependencies)
        #expect(health.savedWorkouts.isEmpty)
    }

    @Test func 許可の画面を出せなければ保存した設定を変えない() async throws {
        let health = InMemoryHealthDataRepository()
        health.failRequests(with: HealthTestError())
        let goals = InMemoryTrainingGoalRepository()
        let dependencies = try makeDependencies(health: health, goals: goals)

        await #expect(throws: HealthTestError.self) {
            try await dependencies.setHealthExportEnabled.execute(true)
        }
        #expect(await goals.isHealthExportEnabled() == nil)
    }

    @Test func オフにするときは許可を求めない() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let goals = InMemoryTrainingGoalRepository(healthExportEnabled: true)
        let dependencies = try makeDependencies(health: health, goals: goals)

        #expect(try await dependencies.setHealthExportEnabled.execute(false) == false)

        #expect(health.requestCount == 0)
        #expect(await goals.isHealthExportEnabled() == false)
    }

    @Test func セットを1つも終えずに終えたトレーニングは書き出さない() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let dependencies = try makeDependencies(
            health: health,
            goals: InMemoryTrainingGoalRepository(healthExportEnabled: true)
        )

        _ = try await dependencies.startWorkout.execute()
        let finished = try await dependencies.finishWorkout.execute()

        #expect(finished.status == .cancelled)
        #expect(health.savedWorkouts.isEmpty)
    }

    @Test func 書き出しに失敗してもトレーニングの終了は保存される() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        health.failSaves(with: HealthTestError())
        let dependencies = try makeDependencies(
            health: health,
            goals: InMemoryTrainingGoalRepository(healthExportEnabled: true)
        )

        let finished = try await finishWorkoutWithOneSet(dependencies)

        #expect(finished.status == .completed)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
        #expect(try await dependencies.getWorkout.execute(id: finished.id)?.status == .completed)
    }

    @Test func ヘルスケア側で書き込みを取り消されたらオフとして扱う() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let dependencies = try makeDependencies(
            health: health,
            goals: InMemoryTrainingGoalRepository(healthExportEnabled: true)
        )

        health.revokeSave()

        #expect(await dependencies.getHealthExportEnabled.execute() == false)
        _ = try await finishWorkoutWithOneSet(dependencies)
        #expect(health.savedWorkouts.isEmpty)
    }
}

/// ヘルスケアの体重・体脂肪率を読む（Issue #65）。
struct BodyCompositionTests {
    private static let sample = BodyComposition(
        weightKg: BodyMeasurement(value: 72.4, measuredAt: Date(timeIntervalSince1970: 1_000_000)),
        bodyFatRatio: BodyMeasurement(value: 0.185, measuredAt: Date(timeIntervalSince1970: 1_000_000))
    )

    @Test func 許可を求める前は読みに行かない() async throws {
        let health = InMemoryHealthDataRepository(composition: Self.sample)
        let useCase = GetBodyCompositionUseCase(health: health)

        #expect(try await useCase.execute() == .empty)
    }

    @Test func 許可を求めた後は最新の値を返す() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, composition: Self.sample)
        let useCase = GetBodyCompositionUseCase(health: health)

        #expect(try await useCase.execute() == Self.sample)
    }
}

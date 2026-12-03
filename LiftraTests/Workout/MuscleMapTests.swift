import Foundation
import Testing
@testable import Liftra

struct MuscleMapTests {
    @Test func 期間と目安は端末に保存され作り直しても読める() async throws {
        let suiteName = "MuscleMapTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).muscleMapPeriod() == nil)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).weeklySetTarget() == nil)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveMuscleMapPeriod(.oneYear)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveWeeklySetTarget(14)

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).muscleMapPeriod() == .oneYear)
        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).weeklySetTarget() == 14)
    }

    @Test(arguments: [(nil, MuscleVolumeLevel.defaultWeeklyTargetSets), (14, 14), (1, 4), (99, 20)] as [(Int?, Int)])
    func 保存した目安は範囲に収めて読む(saved: Int?, expected: Int) async throws {
        let dependencies = try makeDependencies(goals: InMemoryTrainingGoalRepository(weeklySetTarget: saved))

        let summary = try await dependencies.getMuscleMap.execute()

        #expect(summary.weeklySetTarget == expected)
        #expect(summary.period == .default)
    }

    @Test func 目安を範囲外にしても端に寄せて保存する() async {
        let goals = InMemoryTrainingGoalRepository()

        let saved = await SetMuscleMapPreferencesUseCase(goals: goals).execute(weeklySetTarget: 30)

        #expect(saved == 20)
        #expect(await goals.weeklySetTarget() == 20)
    }

    @Test func 期間に入ったセットだけを週あたりに均して部位ごとに出す() async throws {
        let clock = SteppingClock(start: Date(timeIntervalSince1970: 1_796_266_800))
        let goals = InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek)
        let dependencies = try makeDependencies(goals: goals, now: clock.now)
        for _ in 0..<3 {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        }
        _ = try await dependencies.finishWorkout.execute()

        let summary = try await dependencies.getMuscleMap.execute()

        #expect(summary.setsPerWeek[.chest] == 3)
        #expect(summary.setsPerWeek[.quadriceps] == nil)
        #expect(summary.onTargetCount == 0)
    }

    private func makeDependencies(
        goals: InMemoryTrainingGoalRepository,
        now: @escaping @Sendable () -> Date = Date.init
    ) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: goals,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            now: now
        )
    }
}

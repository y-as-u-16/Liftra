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

    @Test(arguments: [
        (nil, MuscleVolumeLevel.defaultWeeklyTargetSets), (14, 14), (4, 4), (20, 20), (3, 4), (21, 20), (1, 4), (99, 20),
    ] as [(Int?, Int)])
    func 保存した目安は範囲に収めて読む(saved: Int?, expected: Int) async throws {
        let dependencies = try makeDependencies(goals: InMemoryTrainingGoalRepository(weeklySetTarget: saved))

        let summary = try await dependencies.getMuscleMap.execute()

        #expect(summary.weeklySetTarget == expected)
        #expect(summary.period == .default)
    }

    @Test(arguments: [(30, 20), (21, 20), (20, 20), (4, 4), (3, 4), (0, 4), (-5, 4)])
    func 目安を範囲外にしても端に寄せて保存する(input: Int, expected: Int) async {
        let goals = InMemoryTrainingGoalRepository()

        let saved = await SetMuscleMapPreferencesUseCase(goals: goals).execute(weeklySetTarget: input)

        #expect(saved == expected)
        #expect(await goals.weeklySetTarget() == expected)
    }

    @Test func 期間より前の記録は数えず期間を延ばすと数える() async throws {
        let clock = SteppingClock(start: Date(timeIntervalSince1970: 1_796_266_800))
        let goals = InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek)
        let dependencies = try makeDependencies(goals: goals, now: clock.now)
        for _ in 0..<2 {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        }
        _ = try await dependencies.finishWorkout.execute()
        clock.advance(by: 10 * 86_400)
        for _ in 0..<3 {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        }
        _ = try await dependencies.finishWorkout.execute()

        let lastWeek = try await dependencies.getMuscleMap.execute()
        await goals.saveMuscleMapPeriod(.oneMonth)
        let lastMonth = try await dependencies.getMuscleMap.execute()

        // 直近1週間は今日を含めて8日、つまり 8/7 週で割る。
        let weekSets = try #require(lastWeek.setsPerWeek[.midChest])
        #expect(abs(weekSets - Self.threeSetsInLastWeek) < 1e-9)
        let monthSets = try #require(lastMonth.setsPerWeek[.midChest])
        #expect(abs(monthSets * lastMonthWeeks(now: clock.now()) - 5) < 1e-9)
    }

    // CI のコンパイラは #expect 内の数値リテラル混じりの式で型推論が時間切れになるため、型を付けて外に出す。
    private static let threeSetsInLastWeek: Double = 3 / (8.0 / 7)

    private func lastMonthWeeks(now: Date) -> Double {
        let calendar = Calendar.current
        let start = MuscleMapPeriod.oneMonth.startDate(now: now, calendar: calendar)
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0
        return Double(days + 1) / 7
    }

    @Test func 非表示にした種目の記録も部位ごとに数える() async throws {
        let dependencies = try makeDependencies(goals: InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek))
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()

        #expect(try await dependencies.archiveExercise.archive(id: Exercise.benchPress.id))
        let summary = try await dependencies.getMuscleMap.execute()

        #expect(summary.setsPerWeek[.midChest] != nil)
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

        let chestSets = try #require(summary.setsPerWeek[.midChest])
        #expect(abs(chestSets - Self.threeSetsInLastWeek) < 1e-9)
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

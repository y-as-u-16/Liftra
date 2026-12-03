import Foundation
import Testing
@testable import Liftra

struct WeeklyGoalTests {
    @Test func 週の目標は端末に保存され作り直しても読める() async throws {
        let suiteName = "WeeklyGoalTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).weeklyGoal() == nil)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveWeeklyGoal(5)

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).weeklyGoal() == 5)
    }

    @Test(arguments: [(nil, WeeklySummary.defaultGoal), (4, 4), (0, 1), (9, 7)] as [(Int?, Int)])
    func 保存した目標は範囲に収めて読む(saved: Int?, expected: Int) async {
        let goal = await GetWeeklyGoalUseCase(goals: InMemoryTrainingGoalRepository(weeklyGoal: saved)).execute()

        #expect(goal == expected)
    }

    @MainActor
    @Test func 分析の週ごとの回数は利用者の目標を使う() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(weeklyGoal: 5),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja"
        )
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.weeklyGoal == 5)
    }
}

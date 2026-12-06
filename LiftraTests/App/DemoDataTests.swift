#if DEBUG
import Foundation
import Testing
@testable import Liftra

struct DemoDataTests {
    private let now = Date(timeIntervalSince1970: 1_796_000_000)

    private func completedWorkouts(_ scenario: DemoData.Scenario) async throws -> [Workout] {
        let container = try LiftraModelContainer.make(inMemory: true)
        try DemoData.seed(scenario, into: container, now: now, languageCode: "ja")
        let dependencies = AppDependencies(container: container, goals: InMemoryTrainingGoalRepository())
        return try await dependencies.getCompletedWorkouts.execute(before: .distantFuture)
    }

    @Test func 履歴のデモは約1年ぶんの記録を入れる() async throws {
        let workouts = try await completedWorkouts(.history)
        let oldest = try #require(workouts.map(\.startedAt).min())

        #expect(workouts.count > 100)
        #expect(now.timeIntervalSince(oldest) > 360 * 86_400)
        #expect(Set(workouts.flatMap { $0.exercises.map(\.exerciseID) }).count >= 40)
    }

    @Test func 履歴のデモにはいろいろなセット種別とメモが入る() async throws {
        let workouts = try await completedWorkouts(.history)
        let setTypes = Set(workouts.flatMap { $0.exercises.flatMap { $0.completedSets.map(\.setType) } })

        #expect(setTypes == Set(SetType.allCases))
        #expect(workouts.contains { $0.note != nil })
        #expect(workouts.contains { $0.routineID == nil })
    }

    @Test func 履歴のデモでも直近はPushなのでホームの見え方は変わらない() async throws {
        let history = try await completedWorkouts(.history)
        let home = try await completedWorkouts(.home)

        let latest = try #require(history.max { $0.startedAt < $1.startedAt })
        let homeLatest = try #require(home.max { $0.startedAt < $1.startedAt })
        #expect(latest.name == homeLatest.name)
        #expect(home.count == 3)
    }
}
#endif

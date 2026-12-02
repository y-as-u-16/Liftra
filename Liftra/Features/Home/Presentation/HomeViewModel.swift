import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    static let recentLimit = 3

    private(set) var summary: WeeklySummary?
    private(set) var activeWorkout: Workout?
    private(set) var recentWorkouts: [Workout] = []
    private(set) var isBusy = false
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func load() async {
        await perform {
            activeWorkout = try await dependencies.getActiveWorkout.execute()
            summary = try await dependencies.getWeeklySummary.execute()
            recentWorkouts = try await dependencies.getRecentWorkouts.execute(limit: Self.recentLimit)
        }
    }

    /// 実施中が無ければ開始する。実施中があれば新しく始めず、それを返して再開してもらう（設計書 8.1）。
    func startOrResume() async -> Workout? {
        if let activeWorkout { return activeWorkout }
        var started: Workout?
        await perform {
            do {
                started = try await dependencies.startWorkout.execute()
            } catch WorkoutError.workoutAlreadyInProgress {
                // Siri など別の経路で開始されていた。新しく作らず、そちらに戻る。
                started = try await dependencies.getActiveWorkout.execute()
            }
            activeWorkout = started
        }
        return started
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await operation()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

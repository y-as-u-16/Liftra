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

    /// 前面に戻るたびに呼ばれる。読み直しは何度呼んでも安全なので、再入防止（isBusy）とは分ける。
    func load() async {
        do {
            activeWorkout = try await dependencies.getActiveWorkout.execute()
            summary = try await dependencies.getWeeklySummary.execute()
            recentWorkouts = try await dependencies.getRecentWorkouts.execute(limit: Self.recentLimit)
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    /// 実施中が無ければ開始する。実施中があれば新しく始めず、それを返して再開してもらう（設計書 8.1）。
    /// 手元の値ではなく保存先を読み直す。Siri が終了・開始していることがあるため。
    func startOrResume() async -> Workout? {
        var result: Workout?
        await perform {
            if let active = try await dependencies.getActiveWorkout.execute() {
                result = active
            } else {
                do {
                    result = try await dependencies.startWorkout.execute()
                } catch WorkoutError.workoutAlreadyInProgress {
                    // 読み直した直後に Siri が開始していた。新しく作らず、そちらに戻る。
                    result = try await dependencies.getActiveWorkout.execute()
                }
            }
            activeWorkout = result
        }
        return result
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

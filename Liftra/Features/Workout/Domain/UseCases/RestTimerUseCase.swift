import Foundation

/// 休憩タイマーの開始・延長・スキップ（設計書 5 章）。どれも実施中トレーニングへの1操作として行う。
struct RestTimerUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.now = now
    }

    /// 今の種目の休憩時間（または指定した秒数）で休憩を始める。
    func start(seconds: Int? = nil) async throws -> Workout {
        try await update { try $0.startingRest(seconds: seconds, at: $1) }
    }

    func extend(by seconds: Int = RestTimer.extensionSeconds) async throws -> Workout {
        try await update { try $0.extendingRest(by: seconds, at: $1) }
    }

    func skip() async throws -> Workout {
        try await update { try $0.skippingRest(at: $1) }
    }

    private func update(_ change: @escaping @Sendable (Workout, Date) throws -> Workout) async throws -> Workout {
        let date = now()
        return try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noActiveWorkout }
            let updated = try change(active, date)
            return (updated, updated)
        }
    }
}

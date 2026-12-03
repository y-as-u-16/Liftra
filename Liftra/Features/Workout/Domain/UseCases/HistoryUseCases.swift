import Foundation

/// 履歴カレンダーと分析のための、完了済みトレーニングの読み出し。
struct GetCompletedWorkoutsUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    /// 期間内を古い順に返す。
    func execute(in interval: DateInterval) async throws -> [Workout] {
        try await workouts.completed(in: interval)
    }

    /// date より前に始めたものすべて。自己ベストの判定で「それより前の記録」に使う。
    func execute(before date: Date) async throws -> [Workout] {
        try await workouts.completed(in: DateInterval(start: .distantPast, end: date))
    }
}

struct GetWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    func execute(id: UUID) async throws -> Workout? {
        try await workouts.workout(id: id)
    }
}

struct DeleteWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    /// 完了済みのトレーニングを消す。実施中や見つからないものは消さず、notFound にする。
    func execute(id: UUID) async throws {
        guard try await workouts.deleteCompleted(id: id) else {
            throw WorkoutError.workoutNotFound
        }
    }
}

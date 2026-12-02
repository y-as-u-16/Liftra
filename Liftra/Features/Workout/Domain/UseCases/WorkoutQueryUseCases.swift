import Foundation

struct GetActiveWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    func execute() async throws -> Workout? {
        try await workouts.active()
    }
}

struct GetRecentWorkoutsUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    func execute(limit: Int) async throws -> [Workout] {
        try await workouts.recentCompleted(limit: limit)
    }
}

struct GetWeeklySummaryUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.calendar = calendar
        self.now = now
    }

    func execute(goal: Int = WeeklySummary.defaultGoal) async throws -> WeeklySummary {
        let date = now()
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return WeeklySummary.make(
            finishedWorkouts: try await workouts.completed(since: weekStart),
            goal: goal,
            now: date,
            calendar: calendar
        )
    }
}

struct GetPreviousRecordUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    func execute(exerciseID: UUID) async throws -> PreviousRecord? {
        guard let workout = try await workouts.latestCompleted(containing: exerciseID) else { return nil }
        return PreviousRecord(workout: workout, exerciseID: exerciseID)
    }
}

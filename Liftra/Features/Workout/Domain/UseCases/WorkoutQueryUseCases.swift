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

/// 利用者が決めた週の目標回数。決めていなければ既定の値。
struct GetWeeklyGoalUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    /// 範囲を後から変えたときに、昔保存した範囲外の値を出さないよう読むときも寄せる。
    func execute() async -> Int {
        guard let saved = await goals.weeklyGoal() else { return WeeklySummary.defaultGoal }
        return min(max(saved, WeeklySummary.goalRange.lowerBound), WeeklySummary.goalRange.upperBound)
    }
}

struct GetWeeklySummaryUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let goals: any TrainingGoalRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        goals: any TrainingGoalRepository,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.goals = goals
        self.calendar = calendar
        self.now = now
    }

    /// 目標は渡されたもの、無ければ利用者が決めたもの、それも無ければ既定の値を使う。
    func execute(goal: Int? = nil) async throws -> WeeklySummary {
        let goal = if let goal { goal } else { await GetWeeklyGoalUseCase(goals: goals).execute() }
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

/// 週の目標回数を決める。分割の数とは別に、週に何回行くかを利用者が選ぶ（Issue #26）。
struct SetWeeklyGoalUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    /// 範囲外は範囲の端に寄せる。保存した値を返す。
    @discardableResult
    func execute(_ goal: Int) async -> Int {
        let clamped = min(max(goal, WeeklySummary.goalRange.lowerBound), WeeklySummary.goalRange.upperBound)
        await goals.saveWeeklyGoal(clamped)
        return clamped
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

/// 分析で最後に見ていた種目を覚えておく（Issue #79）。開くたびに補助種目へ戻されないように。
struct AnalyticsExercisePreferenceUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    func lastViewed() async -> UUID? {
        await goals.analyticsExerciseID()
    }

    func save(_ exerciseID: UUID) async {
        await goals.saveAnalyticsExerciseID(exerciseID)
    }
}

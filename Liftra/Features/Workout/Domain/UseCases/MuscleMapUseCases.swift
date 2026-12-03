import Foundation

/// ホームの筋肉マップに出す内容（Issue #33）。
struct MuscleMapSummary: Equatable, Sendable {
    let period: MuscleMapPeriod
    let weeklySetTarget: Int
    let setsPerWeek: [Muscle: Double]

    var onTargetCount: Int {
        MuscleVolume.onTargetCount(in: setsPerWeek, target: weeklySetTarget)
    }
}

struct GetMuscleMapUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository
    private let goals: any TrainingGoalRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        goals: any TrainingGoalRepository,
        calendar: Calendar,
        now: @escaping @Sendable () -> Date
    ) {
        self.workouts = workouts
        self.exercises = exercises
        self.goals = goals
        self.calendar = calendar
        self.now = now
    }

    func execute() async throws -> MuscleMapSummary {
        let period = await goals.muscleMapPeriod() ?? .default
        let target = MuscleMapTarget.clamped(await goals.weeklySetTarget() ?? MuscleVolumeLevel.defaultWeeklyTargetSets)
        let now = now()
        let start = period.startDate(now: now, calendar: calendar)
        let inPeriod = try await workouts.completed(in: DateInterval(start: start, end: max(start, now)))
        let known = try await exercises.all() + exercises.archived()
        let muscles = Dictionary(known.compactMap { exercise in exercise.primaryMuscle.map { (exercise.id, $0) } }, uniquingKeysWith: { first, _ in first })
        let sets = TrainingSummary.setsByMuscle(workouts: inPeriod) { muscles[$0] }
        return MuscleMapSummary(
            period: period,
            weeklySetTarget: target,
            setsPerWeek: MuscleVolume.setsPerWeek(sets: sets, from: start, to: now, calendar: calendar)
        )
    }
}

struct SetMuscleMapPreferencesUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    func execute(period: MuscleMapPeriod) async {
        await goals.saveMuscleMapPeriod(period)
    }

    /// 範囲外は範囲の端に寄せる。保存した値を返す。
    @discardableResult
    func execute(weeklySetTarget target: Int) async -> Int {
        let clamped = MuscleMapTarget.clamped(target)
        await goals.saveWeeklySetTarget(clamped)
        return clamped
    }
}

enum MuscleMapTarget {
    /// 範囲を後から変えたときに、昔保存した範囲外の値を出さないよう読むときも寄せる。
    static func clamped(_ target: Int) -> Int {
        min(max(target, MuscleVolumeLevel.weeklyTargetRange.lowerBound), MuscleVolumeLevel.weeklyTargetRange.upperBound)
    }
}

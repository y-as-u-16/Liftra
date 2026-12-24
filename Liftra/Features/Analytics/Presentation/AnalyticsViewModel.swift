import Foundation
import Observation

enum BodyCompositionState: Equatable {
    /// ヘルスケアが無い端末では枠ごと出さない。
    case hidden
    case needsAccess
    case loaded(BodyComposition)
}

/// 概観のカードと「すべての種目」の1行。
struct AnalyticsExerciseItem: Equatable, Identifiable, Sendable {
    let trend: ExerciseTrend
    let weeksSinceBest: Int?
    let isPinned: Bool

    var id: UUID { trend.exerciseID }
}

/// 分析の概観（Issue #84）。集計は保存せず、開くたびに完了済みトレーニングから計算する。
@MainActor
@Observable
final class AnalyticsViewModel {
    static let recentRecordLimit = 4

    var period: AnalyticsPeriod = .threeMonths
    private(set) var weeklyGoal = WeeklySummary.defaultGoal
    private(set) var weeklySetTarget = MuscleVolumeLevel.defaultWeeklyTargetSets
    private(set) var summary: TrainingSummary?
    /// 同じ長さの前の期間。全期間には無い。
    private(set) var previousSummary: TrainingSummary?
    private(set) var weeks: [TrainingWeeks.Week] = []
    private(set) var achievement = WeeklyGoalAchievement(achieved: 0, total: 0)
    private(set) var keyExercises: [AnalyticsExerciseItem] = []
    private(set) var allExercises: [AnalyticsExerciseItem] = []
    private(set) var recentRecords: [PersonalRecordEvent] = []
    private(set) var muscleRows: [MuscleBalanceRow] = []
    private(set) var hasAnyWorkouts = false
    private(set) var hasLoaded = false
    private(set) var bodyComposition: BodyCompositionState = .hidden
    var errorMessage: LocalizedStringResource?

    private var periodWorkouts: [Workout] = []
    private var muscleWeights: [UUID: [Muscle: Double]] = [:]
    private var periodStart = Date.distantPast
    private var periodEnd = Date.distantPast
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    var hasWorkoutsInPeriod: Bool { (summary?.workoutCount ?? 0) > 0 }

    var biggestGain: ExerciseTrend? {
        ExerciseTrend.biggestGain(in: keyExercises.map(\.trend))
    }

    var onTargetMuscleCount: Int {
        MuscleBalance.onTargetCount(in: muscleRows)
    }

    /// 期間を素早く切り替えたとき、先に始めた読み込みが後から終わって別の期間の数字を出さないようにする。
    private var latestLoadID = 0

    func load() async {
        latestLoadID += 1
        let loadID = latestLoadID
        let period = period
        do {
            let now = dependencies.now()
            let calendar = dependencies.calendar
            let all = try await dependencies.getCompletedWorkouts.execute(before: .distantFuture)
            let exercises = try await dependencies.getExercises.allIncludingArchived()
            let goal = await dependencies.getWeeklyGoal.execute()
            let pinned = await dependencies.analyticsPreferences.pinnedExerciseIDs()
            let target = await dependencies.analyticsPreferences.weeklySetTarget()
            guard loadID == latestLoadID else { return }

            let start = period.startDate(now: now, calendar: calendar) ?? all.map(\.startedAt).min() ?? now
            let inPeriod = all.filter { $0.startedAt >= start }
            let previous = period.previousStartDate(now: now, calendar: calendar).map { previousStart in
                all.filter { $0.startedAt >= previousStart && $0.startedAt < start }
            }
            let known = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            weeklyGoal = goal
            weeklySetTarget = target
            hasAnyWorkouts = !all.isEmpty
            periodWorkouts = inPeriod
            periodStart = start
            periodEnd = now
            muscleWeights = known.mapValues(\.muscleWeights)
            let meaning = { (id: UUID) in known[id]?.weightMeaning ?? .lifted }
            summary = TrainingSummary.make(workouts: inPeriod, weightMeaning: meaning) { known[$0]?.groupWeights }
            previousSummary = previous.map { TrainingSummary.make(workouts: $0, weightMeaning: meaning) { known[$0]?.groupWeights } }
            weeks = TrainingWeeks.counts(of: inPeriod.map(\.startedAt), from: start, to: now, calendar: calendar)
            achievement = WeeklyGoalAchievement.make(weeks: weeks, goal: goal, periodStart: start ?? inPeriod.map(\.startedAt).min() ?? now)
            let muscleSets = TrainingSummary.setsByMuscle(workouts: inPeriod) { known[$0]?.muscleWeights ?? [:] }
            muscleRows = MuscleBalance.rows(
                setsPerWeek: MuscleVolume.setsPerWeek(sets: muscleSets, from: start, to: now, calendar: calendar),
                target: target
            )

            let events = PersonalRecords.events(in: all, weightMeaning: meaning)
            recentRecords = Array(events.filter { $0.date >= start }.prefix(Self.recentRecordLimit))
            let trained = ExerciseProgress.mostTrained(in: all)
            let trendStart = period.startDate(now: now, calendar: calendar)
            allExercises = trained.map { exercise in
                AnalyticsExerciseItem(
                    trend: ExerciseTrend.make(
                        exerciseID: exercise.exerciseID,
                        exerciseName: exercise.exerciseName,
                        points: ExerciseProgress.points(for: exercise.exerciseID, in: all, weightMeaning: meaning(exercise.exerciseID)),
                        from: trendStart
                    ),
                    weeksSinceBest: ExerciseStagnation.weeksSinceBest(of: exercise.exerciseID, workouts: all, events: events, now: now, calendar: calendar),
                    isPinned: pinned.contains(exercise.exerciseID)
                )
            }
            let primaryLifts = Set(exercises.filter { $0.masterKey.map(ExerciseProgress.primaryLiftKeys.contains) == true }.map(\.id))
            let items = Dictionary(allExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            keyExercises = KeyExercises.select(trained: trained, pinned: pinned, primaryLifts: primaryLifts).compactMap { items[$0] }
            hasLoaded = true
        } catch {
            guard loadID == latestLoadID else { return }
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func muscleTrend(for muscle: Muscle) -> [MuscleTrend.Week] {
        MuscleTrend.weekly(
            muscle,
            workouts: periodWorkouts,
            weights: { [muscleWeights] in muscleWeights[$0] ?? [:] },
            from: periodStart,
            to: periodEnd,
            calendar: dependencies.calendar
        )
    }

    func exerciseViewModel(for exerciseID: UUID) -> ExerciseAnalyticsViewModel {
        ExerciseAnalyticsViewModel(exerciseID: exerciseID, period: period, dependencies: dependencies)
    }

    func select(period: AnalyticsPeriod) async {
        self.period = period
        await load()
    }

    func loadBodyComposition() async {
        switch await dependencies.getHealthAccessStatus.execute() {
        case .unavailable:
            bodyComposition = .hidden
        case .notRequested:
            bodyComposition = .needsAccess
        case .requested:
            do {
                bodyComposition = .loaded(try await dependencies.getBodyComposition.execute())
            } catch {
                // 画面を離れた取り消しや一時的な不調で、出ていた値を消さない。初回だけ「—」の枠にする。
                if case .loaded = bodyComposition { return }
                bodyComposition = .loaded(.empty)
            }
        }
    }

    func connectHealth() async {
        do {
            try await dependencies.requestHealthAccess.execute()
        } catch {
            errorMessage = "Couldn't connect to Apple Health. Please try again."
        }
        await loadBodyComposition()
    }
}

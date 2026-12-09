import Foundation
import Observation

enum ProgressMetric: String, CaseIterable, Identifiable, Sendable {
    case estimatedOneRepMax
    case maxWeight
    case maxReps

    var id: String { rawValue }

    func value(of point: ExerciseProgressPoint) -> Double? {
        switch self {
        case .estimatedOneRepMax: point.bestEstimatedOneRepMaxKg
        case .maxWeight: point.maxWeightKg
        case .maxReps: point.maxReps.map(Double.init)
        }
    }

    func sourceSet(of point: ExerciseProgressPoint) -> LoggedSetValue? {
        switch self {
        case .estimatedOneRepMax: point.bestEstimateSet
        case .maxWeight: point.topWeightSet
        case .maxReps: point.topRepsSet
        }
    }
}

enum BodyCompositionState: Equatable {
    /// ヘルスケアが無い端末では枠ごと出さない。
    case hidden
    case needsAccess
    case loaded(BodyComposition)
}

/// 分析画面（docs/ui-spec-phase4.md 3.4）。集計は保存せず、開くたびに完了済みトレーニングから計算する。
@MainActor
@Observable
final class AnalyticsViewModel {
    private(set) var weeklyGoal = WeeklySummary.defaultGoal
    static let recentRecordLimit = 4

    var period: AnalyticsPeriod = .threeMonths
    private(set) var summary: TrainingSummary?
    private(set) var weeks: [TrainingWeeks.Week] = []
    private(set) var muscleLoads: [MuscleGroupLoad] = []
    private(set) var trainedExercises: [TrainedExercise] = []
    private(set) var recentRecords: [PersonalRecordEvent] = []
    private(set) var selectedExerciseID: UUID?
    var metric: ProgressMetric = .estimatedOneRepMax
    private(set) var hasLoaded = false
    private(set) var bodyComposition: BodyCompositionState = .hidden
    var errorMessage: LocalizedStringResource?

    private var periodWorkouts: [Workout] = []
    private var allEvents: [PersonalRecordEvent] = []
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    var hasWorkouts: Bool { (summary?.workoutCount ?? 0) > 0 }

    var selectedExercise: TrainedExercise? {
        trainedExercises.first { $0.exerciseID == selectedExerciseID }
    }

    /// グラフのドラッグ中は毎フレーム描き直されるので、種目か期間が変わったときだけ計算する。
    private(set) var points: [ExerciseProgressPoint] = []

    /// 重量の記録が無い種目（自重・回数だけ）は最大回数だけを見る。
    var availableMetrics: [ProgressMetric] {
        points.contains { $0.maxWeightKg != nil } ? [.estimatedOneRepMax, .maxWeight] : [.maxReps]
    }

    var effectiveMetric: ProgressMetric {
        availableMetrics.contains(metric) ? metric : availableMetrics[0]
    }

    var chartValues: [(point: ExerciseProgressPoint, value: Double)] {
        points.compactMap { point in effectiveMetric.value(of: point).map { (point, $0) } }
    }

    /// 期間の最初の点からの増減。点が2つ未満なら出さない。
    var change: Double? {
        guard chartValues.count >= 2, let first = chartValues.first, let last = chartValues.last else { return nil }
        return last.value - first.value
    }

    var daysSinceLastRecord: Int? {
        guard let selectedExerciseID,
              let date = PersonalRecords.lastRecordDate(of: selectedExerciseID, in: allEvents) else { return nil }
        let calendar = dependencies.calendar
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: dependencies.now())).day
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
            let lastViewed = await dependencies.analyticsExercisePreference.lastViewed()
            guard loadID == latestLoadID else { return }
            let start = period.startDate(now: now, calendar: calendar) ?? all.first?.startedAt ?? now
            let inPeriod = all.filter { $0.startedAt >= start }
            let groups = Dictionary(exercises.map { ($0.id, $0.groupWeights) }, uniquingKeysWith: { first, _ in first })
            let bodyweight = Set(exercises.filter { $0.equipment == .bodyweight }.map(\.id))

            weeklyGoal = goal
            periodWorkouts = inPeriod
            let made = TrainingSummary.make(workouts: inPeriod) { groups[$0] }
            summary = made
            weeks = TrainingWeeks.counts(of: inPeriod.map(\.startedAt), from: start, to: now, calendar: calendar)
            muscleLoads = MuscleLoads.make(workouts: inPeriod, exercises: exercises, from: start, to: now, calendar: calendar)
            allEvents = PersonalRecords.events(in: all) { bodyweight.contains($0) }
            recentRecords = Array(allEvents.filter { $0.date >= start }.prefix(Self.recentRecordLimit))
            trainedExercises = ExerciseProgress.mostTrained(in: inPeriod)
            if selectedExerciseID == nil || selectedExercise == nil {
                let primaryLifts = Set(exercises.filter { $0.masterKey.map(ExerciseProgress.primaryLiftKeys.contains) == true }.map(\.id))
                selectedExerciseID = ExerciseProgress.defaultExercise(in: trainedExercises, lastViewed: lastViewed, primaryLifts: primaryLifts)
            }
            updatePoints()
            hasLoaded = true
        } catch {
            guard loadID == latestLoadID else { return }
            errorMessage = ErrorMessages.message(for: error)
        }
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

    func select(period: AnalyticsPeriod) async {
        self.period = period
        await load()
    }

    func selectExercise(_ id: UUID) async {
        selectedExerciseID = id
        updatePoints()
        await dependencies.analyticsExercisePreference.save(id)
    }

    private func updatePoints() {
        points = selectedExerciseID.map { ExerciseProgress.points(for: $0, in: periodWorkouts) } ?? []
    }
}

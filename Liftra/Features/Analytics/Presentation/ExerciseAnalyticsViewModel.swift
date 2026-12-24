import Foundation
import Observation

/// 種目ページ（Issue #84, #81）。グラフと増減は期間内、自己ベスト・最近の記録・停滞は全期間で見る。
@MainActor
@Observable
final class ExerciseAnalyticsViewModel {
    static let recentLimit = 5

    let exerciseID: UUID
    var period: AnalyticsPeriod
    var metric: ProgressMetric = .estimatedOneRepMax
    private(set) var exerciseName = ""
    /// 全期間の点。古い順。
    private(set) var allPoints: [ExerciseProgressPoint] = []
    /// グラフのドラッグ中は毎フレーム描き直されるので、期間が変わったときだけ絞り込む。
    private(set) var points: [ExerciseProgressPoint] = []
    private(set) var bests = ExerciseBests.empty
    private(set) var weeksSinceBest: Int?
    private(set) var isPinned = false
    private(set) var hasLoaded = false
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies

    init(exerciseID: UUID, period: AnalyticsPeriod, dependencies: AppDependencies) {
        self.exerciseID = exerciseID
        self.period = period
        self.dependencies = dependencies
    }

    var availableMetrics: [ProgressMetric] {
        ProgressMetric.available(for: allPoints)
    }

    var effectiveMetric: ProgressMetric {
        availableMetrics.contains(metric) ? metric : availableMetrics[0]
    }

    var chartValues: [(point: ExerciseProgressPoint, value: Double)] {
        points.compactMap { point in effectiveMetric.value(of: point).map { (point, $0) } }
    }

    /// 期間内の最初の点からの増減。点が2つ未満なら出さない。
    var change: Double? {
        guard chartValues.count >= 2, let first = chartValues.first, let last = chartValues.last else { return nil }
        return last.value - first.value
    }

    /// 新しい順。
    var recentPoints: [ExerciseProgressPoint] {
        Array(allPoints.suffix(Self.recentLimit).reversed())
    }

    func load() async {
        do {
            let now = dependencies.now()
            let calendar = dependencies.calendar
            let all = try await dependencies.getCompletedWorkouts.execute(before: .distantFuture)
            let exercises = try await dependencies.getExercises.allIncludingArchived()
            let pinned = await dependencies.analyticsPreferences.pinnedExerciseIDs()
            let meanings = Dictionary(exercises.map { ($0.id, $0.weightMeaning) }, uniquingKeysWith: { first, _ in first })
            let events = PersonalRecords.events(in: all) { meanings[$0] ?? .lifted }

            allPoints = ExerciseProgress.points(for: exerciseID, in: all, weightMeaning: meanings[exerciseID] ?? .lifted)
            // 記録時点の名前を出す。後から種目名を変えても、分析の他の場所と同じ名前にそろう。
            exerciseName = ExerciseProgress.mostTrained(in: all).first { $0.exerciseID == exerciseID }?.exerciseName
                ?? exercises.first { $0.id == exerciseID }?.displayName(languageCode: AppLanguage.currentCode)
                ?? ""
            bests = ExerciseBests.make(points: allPoints)
            weeksSinceBest = ExerciseStagnation.weeksSinceBest(of: exerciseID, workouts: all, events: events, now: now, calendar: calendar)
            isPinned = pinned.contains(exerciseID)
            updatePoints(now: now)
            hasLoaded = true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func select(period: AnalyticsPeriod) {
        self.period = period
        updatePoints(now: dependencies.now())
    }

    func togglePin() async {
        isPinned = await dependencies.analyticsPreferences.togglePin(exerciseID).contains(exerciseID)
    }

    private func updatePoints(now: Date) {
        let start = period.startDate(now: now, calendar: dependencies.calendar)
        points = allPoints.filter { point in start.map { point.date >= $0 } ?? true }
    }
}

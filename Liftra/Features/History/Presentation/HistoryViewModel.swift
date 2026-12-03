import Foundation
import Observation

/// 履歴カレンダー（docs/ui-spec-phase4.md 3.2）。
@MainActor
@Observable
final class HistoryViewModel {
    private(set) var month: TrainingMonth?
    /// 連続週を数えるため、表示中の月より前も含めた完了済みの開始日時。
    private(set) var allWorkoutDates: [Date] = []
    private(set) var monthDuration: TimeInterval = 0
    /// nil のときは月全体を一覧に出す。
    private(set) var selectedDay: Date?
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies
    private var displayedMonth: Date

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        displayedMonth = dependencies.now()
    }

    var calendar: Calendar { dependencies.calendar }
    var today: Date { calendar.startOfDay(for: dependencies.now()) }

    var isShowingCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: dependencies.now(), toGranularity: .month)
    }

    private(set) var consecutiveWeeks = 0

    var totalWorkoutCount: Int { allWorkoutDates.count }

    /// 一覧に出すトレーニング。新しい順。
    private(set) var listedWorkouts: [Workout] = []

    /// 月送りを連打したとき、先に始めた読み込みが後から終わって表示を巻き戻さないようにする。
    private var latestLoadID = 0

    func load() async {
        latestLoadID += 1
        let loadID = latestLoadID
        let targetMonth = displayedMonth
        do {
            let all = try await dependencies.getCompletedWorkouts.execute(before: .distantFuture)
            guard loadID == latestLoadID else { return }
            allWorkoutDates = all.map(\.startedAt)
            consecutiveWeeks = TrainingWeeks.consecutiveWeeks(of: allWorkoutDates, now: dependencies.now(), calendar: calendar)
            let built = TrainingMonth.make(containing: targetMonth, workouts: all, calendar: calendar)
            month = built
            monthDuration = TrainingSummary.make(workouts: built.days.flatMap { built.workouts(on: $0) }) { _ in nil }.duration
            if let selectedDay, !built.interval.contains(selectedDay) {
                self.selectedDay = nil
            }
            updateListedWorkouts()
        } catch {
            guard loadID == latestLoadID else { return }
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    private func updateListedWorkouts() {
        guard let month else {
            listedWorkouts = []
            return
        }
        let workouts = selectedDay.map { month.workouts(on: $0) }
            ?? month.days.flatMap { month.workouts(on: $0) }
        listedWorkouts = workouts.reversed()
    }

    func showMonth(offset: Int) async {
        guard let moved = calendar.date(byAdding: .month, value: offset, to: displayedMonth) else { return }
        displayedMonth = moved
        selectedDay = nil
        await load()
    }

    func showToday() async {
        displayedMonth = dependencies.now()
        selectedDay = nil
        await load()
    }

    /// 同じ日をもう一度選ぶと、月全体の表示に戻す。
    func select(_ day: Date) {
        selectedDay = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } == true ? nil : day
        updateListedWorkouts()
    }
}

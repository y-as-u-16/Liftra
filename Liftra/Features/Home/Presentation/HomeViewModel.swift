import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    static let recentLimit = 1

    private(set) var summary: WeeklySummary?
    private(set) var activeWorkout: Workout?
    private(set) var recentWorkouts: [Workout] = []
    private(set) var split: Split = .empty
    private(set) var muscleMap: MuscleMapSummary?
    private(set) var isBusy = false
    var errorMessage: LocalizedStringResource?

    var lastWorkout: Workout? { recentWorkouts.first }
    var routines: [Routine] { split.routines }
    var nextRoutine: Routine? { split.next }

    /// ルーティンを使わない人には「自由に開始」を主ボタンにする（docs/ui-spec-phase4.md 3.1）。
    /// 直近がルーティンなしなら、次のルーティンを勧めても外れやすい。
    var prefersFreeStart: Bool {
        nextRoutine == nil || lastWorkout.map { $0.routineID == nil } == true
    }

    /// 開始ボタンの横の「ほかの始め方」を出すか。メニューが無いと中身が開始ボタンと同じ1つだけになり、
    /// 押しても意味が無かった（Issue #80）。
    var hasOtherWaysToStart: Bool {
        !routines.isEmpty
    }

    private let dependencies: AppDependencies
    @ObservationIgnored private var muscleMapRequest = 0

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func makeSettingsViewModel() -> SettingsViewModel {
        SettingsViewModel(dependencies: dependencies)
    }

    /// 前面に戻るたびに呼ばれる。読み直しは何度呼んでも安全なので、再入防止（isBusy）とは分ける。
    func load() async {
        do {
            activeWorkout = try await dependencies.getActiveWorkout.execute()
            summary = try await dependencies.getWeeklySummary.execute()
            recentWorkouts = try await dependencies.getRecentWorkouts.execute(limit: Self.recentLimit)
            split = try await dependencies.getSplit.execute()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
        await reloadMuscleMap()
    }

    func setMuscleMapPeriod(_ period: MuscleMapPeriod) async {
        await dependencies.setMuscleMapPreferences.execute(period: period)
        await reloadMuscleMap()
    }

    func setWeeklySetTarget(_ target: Int) async {
        await dependencies.setMuscleMapPreferences.execute(weeklySetTarget: target)
        await reloadMuscleMap()
    }

    /// 期間を続けて押すと集計が並走し、先に頼んだ結果が後から届いて上書きすることがある。最後に頼んだ結果だけを使う。
    private func reloadMuscleMap() async {
        muscleMapRequest += 1
        let request = muscleMapRequest
        do {
            let summary = try await dependencies.getMuscleMap.execute()
            guard request == muscleMapRequest else { return }
            muscleMap = summary
        } catch {
            guard request == muscleMapRequest else { return }
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func setWeeklyGoal(_ goal: Int) async {
        await dependencies.setWeeklyGoal.execute(goal)
        do {
            summary = try await dependencies.getWeeklySummary.execute()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    /// 分割法の1日分から始める。実施中があれば新しく始めず、それを再開する（設計書 8.1）。
    func start(_ routine: Routine) async -> Workout? {
        var result: Workout?
        await perform {
            if let active = try await dependencies.getActiveWorkout.execute() {
                result = active
            } else {
                result = try await dependencies.startWorkoutFromRoutine.execute(routineID: routine.id)
            }
            activeWorkout = result
        }
        return result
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

import Foundation

/// 利用者が決めるトレーニングの目標。分割の数と週の回数は別物なので、それぞれ持つ（Issue #26）。
protocol TrainingGoalRepository: Sendable {
    /// 未設定なら nil。
    func weeklyGoal() async -> Int?
    func saveWeeklyGoal(_ goal: Int) async
}

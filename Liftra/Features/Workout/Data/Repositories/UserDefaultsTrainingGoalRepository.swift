import Foundation

/// 目標は端末の設定に近い1つの値なので、SwiftData のモデルを足さずに UserDefaults に置く。
struct UserDefaultsTrainingGoalRepository: TrainingGoalRepository {
    static let weeklyGoalKey = "weeklyGoal"

    /// UserDefaults は Sendable でないため、スイート名だけを持って使うたびに開く。nil は標準。
    private let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    func weeklyGoal() async -> Int? {
        defaults.object(forKey: Self.weeklyGoalKey) as? Int
    }

    func saveWeeklyGoal(_ goal: Int) async {
        defaults.set(goal, forKey: Self.weeklyGoalKey)
    }
}

/// デモとテスト用。端末の設定を汚さない。
actor InMemoryTrainingGoalRepository: TrainingGoalRepository {
    private var goal: Int?

    init(weeklyGoal: Int? = nil) {
        goal = weeklyGoal
    }

    func weeklyGoal() -> Int? { goal }
    func saveWeeklyGoal(_ goal: Int) { self.goal = goal }
}

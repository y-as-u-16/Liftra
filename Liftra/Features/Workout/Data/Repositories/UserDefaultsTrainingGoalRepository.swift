import Foundation

/// 目標は端末の設定に近い小さな値なので、SwiftData のモデルを足さずに UserDefaults に置く。
struct UserDefaultsTrainingGoalRepository: TrainingGoalRepository {
    static let weeklyGoalKey = "weeklyGoal"
    static let weeklySetTargetKey = "muscleMapWeeklySetTarget"
    static let muscleMapPeriodKey = "muscleMapPeriod"
    static let rotationEnabledKey = "rotationEnabled"
    static let restTimerEnabledKey = "restTimerEnabled"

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

    func weeklySetTarget() async -> Int? {
        defaults.object(forKey: Self.weeklySetTargetKey) as? Int
    }

    func saveWeeklySetTarget(_ target: Int) async {
        defaults.set(target, forKey: Self.weeklySetTargetKey)
    }

    func muscleMapPeriod() async -> MuscleMapPeriod? {
        defaults.string(forKey: Self.muscleMapPeriodKey).flatMap(MuscleMapPeriod.init(rawValue:))
    }

    func saveMuscleMapPeriod(_ period: MuscleMapPeriod) async {
        defaults.set(period.rawValue, forKey: Self.muscleMapPeriodKey)
    }

    func isRotationEnabled() async -> Bool? {
        defaults.object(forKey: Self.rotationEnabledKey) as? Bool
    }

    func saveRotationEnabled(_ isEnabled: Bool) async {
        defaults.set(isEnabled, forKey: Self.rotationEnabledKey)
    }

    func isRestTimerEnabled() async -> Bool? {
        defaults.object(forKey: Self.restTimerEnabledKey) as? Bool
    }

    func saveRestTimerEnabled(_ isEnabled: Bool) async {
        defaults.set(isEnabled, forKey: Self.restTimerEnabledKey)
    }
}

/// デモとテスト用。端末の設定を汚さない。
actor InMemoryTrainingGoalRepository: TrainingGoalRepository {
    private var goal: Int?
    private var setTarget: Int?
    private var period: MuscleMapPeriod?
    private var rotationEnabled: Bool?
    private var restTimerEnabled: Bool?

    init(
        weeklyGoal: Int? = nil,
        weeklySetTarget: Int? = nil,
        muscleMapPeriod: MuscleMapPeriod? = nil,
        rotationEnabled: Bool? = nil,
        restTimerEnabled: Bool? = nil
    ) {
        self.rotationEnabled = rotationEnabled
        self.restTimerEnabled = restTimerEnabled
        goal = weeklyGoal
        setTarget = weeklySetTarget
        period = muscleMapPeriod
    }

    func weeklyGoal() -> Int? { goal }
    func saveWeeklyGoal(_ goal: Int) { self.goal = goal }
    func weeklySetTarget() -> Int? { setTarget }
    func saveWeeklySetTarget(_ target: Int) { setTarget = target }
    func muscleMapPeriod() -> MuscleMapPeriod? { period }
    func saveMuscleMapPeriod(_ period: MuscleMapPeriod) { self.period = period }
    func isRotationEnabled() -> Bool? { rotationEnabled }
    func saveRotationEnabled(_ isEnabled: Bool) { rotationEnabled = isEnabled }
    func isRestTimerEnabled() -> Bool? { restTimerEnabled }
    func saveRestTimerEnabled(_ isEnabled: Bool) { restTimerEnabled = isEnabled }
}

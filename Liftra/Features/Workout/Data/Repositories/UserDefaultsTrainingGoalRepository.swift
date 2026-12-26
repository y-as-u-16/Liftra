import Foundation

/// 目標は端末の設定に近い小さな値なので、SwiftData のモデルを足さずに UserDefaults に置く。
struct UserDefaultsTrainingGoalRepository: TrainingGoalRepository {
    static let weeklyGoalKey = "weeklyGoal"
    static let weeklySetTargetKey = "muscleMapWeeklySetTarget"
    static let muscleMapPeriodKey = "muscleMapPeriod"
    static let rotationEnabledKey = "rotationEnabled"
    static let rotationNextChoiceKey = "rotationNextChoice"
    static let restTimerEnabledKey = "restTimerEnabled"
    static let healthExportEnabledKey = "healthExportEnabled"
    static let pendingHealthExportIDsKey = "pendingHealthExportIDs"
    static let pinnedExerciseIDsKey = "analyticsPinnedExerciseIDs"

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

    func rotationNextChoice() async -> RotationNextChoice? {
        defaults.data(forKey: Self.rotationNextChoiceKey).flatMap { try? JSONDecoder().decode(RotationNextChoice.self, from: $0) }
    }

    func saveRotationNextChoice(_ choice: RotationNextChoice) async {
        guard let data = try? JSONEncoder().encode(choice) else { return }
        defaults.set(data, forKey: Self.rotationNextChoiceKey)
    }

    func isRestTimerEnabled() async -> Bool? {
        defaults.object(forKey: Self.restTimerEnabledKey) as? Bool
    }

    func saveRestTimerEnabled(_ isEnabled: Bool) async {
        defaults.set(isEnabled, forKey: Self.restTimerEnabledKey)
    }

    func isHealthExportEnabled() async -> Bool? {
        defaults.object(forKey: Self.healthExportEnabledKey) as? Bool
    }

    func saveHealthExportEnabled(_ isEnabled: Bool) async {
        defaults.set(isEnabled, forKey: Self.healthExportEnabledKey)
    }

    func pendingHealthExportIDs() async -> [UUID] {
        (defaults.stringArray(forKey: Self.pendingHealthExportIDsKey) ?? []).compactMap(UUID.init(uuidString:))
    }

    func savePendingHealthExportIDs(_ ids: [UUID]) async {
        defaults.set(ids.map(\.uuidString), forKey: Self.pendingHealthExportIDsKey)
    }

    func pinnedExerciseIDs() async -> [UUID] {
        (defaults.stringArray(forKey: Self.pinnedExerciseIDsKey) ?? []).compactMap(UUID.init(uuidString:))
    }

    func savePinnedExerciseIDs(_ ids: [UUID]) async {
        defaults.set(ids.map(\.uuidString), forKey: Self.pinnedExerciseIDsKey)
    }

    /// 起動時に種目をまとめる処理から、画面が読む前に呼ぶ（Issue #148）。待たずに済むよう async にしない。
    func replacePinnedExerciseIDs(_ replacements: [UUID: UUID]) {
        let pinned = (defaults.stringArray(forKey: Self.pinnedExerciseIDsKey) ?? []).compactMap(UUID.init(uuidString:))
        guard pinned.contains(where: { replacements[$0] != nil }) else { return }
        let replaced = pinned.reduce(into: [UUID]()) { result, id in
            let id = replacements[id] ?? id
            if !result.contains(id) { result.append(id) }
        }
        defaults.set(replaced.map(\.uuidString), forKey: Self.pinnedExerciseIDsKey)
    }
}

/// デモとテスト用。端末の設定を汚さない。
actor InMemoryTrainingGoalRepository: TrainingGoalRepository {
    private var goal: Int?
    private var setTarget: Int?
    private var period: MuscleMapPeriod?
    private var rotationEnabled: Bool?
    private var nextChoice: RotationNextChoice?
    private var restTimerEnabled: Bool?
    private var healthExportEnabled: Bool?
    private var pendingHealthExports: [UUID] = []
    private var pinnedExercises: [UUID] = []

    init(
        weeklyGoal: Int? = nil,
        weeklySetTarget: Int? = nil,
        muscleMapPeriod: MuscleMapPeriod? = nil,
        rotationEnabled: Bool? = nil,
        restTimerEnabled: Bool? = nil,
        healthExportEnabled: Bool? = nil
    ) {
        self.rotationEnabled = rotationEnabled
        self.restTimerEnabled = restTimerEnabled
        self.healthExportEnabled = healthExportEnabled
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
    func rotationNextChoice() -> RotationNextChoice? { nextChoice }
    func saveRotationNextChoice(_ choice: RotationNextChoice) { nextChoice = choice }
    func isRestTimerEnabled() -> Bool? { restTimerEnabled }
    func saveRestTimerEnabled(_ isEnabled: Bool) { restTimerEnabled = isEnabled }
    func isHealthExportEnabled() -> Bool? { healthExportEnabled }
    func saveHealthExportEnabled(_ isEnabled: Bool) { healthExportEnabled = isEnabled }
    func pendingHealthExportIDs() -> [UUID] { pendingHealthExports }
    func savePendingHealthExportIDs(_ ids: [UUID]) { pendingHealthExports = ids }
    func pinnedExerciseIDs() -> [UUID] { pinnedExercises }
    func savePinnedExerciseIDs(_ ids: [UUID]) { pinnedExercises = ids }
}

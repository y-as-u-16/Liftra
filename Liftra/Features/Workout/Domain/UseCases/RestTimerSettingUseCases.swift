import Foundation

/// 休憩タイマーを使うか。使わない人には、セットを記録しても休憩を始めない（Issue #56）。
struct RestTimerSetting: Sendable {
    /// 通知や表示が邪魔になる人の方が多いため、欲しい人だけがオンにする。
    static let isEnabledByDefault = false
    static let alwaysOn = RestTimerSetting { true }

    let isEnabled: @Sendable () async -> Bool

    init(isEnabled: @escaping @Sendable () async -> Bool) {
        self.isEnabled = isEnabled
    }

    init(goals: any TrainingGoalRepository) {
        self.init { await goals.isRestTimerEnabled() ?? Self.isEnabledByDefault }
    }
}

extension Workout {
    /// この操作で始まった休憩だけを取り消す。休憩に触れない操作（種類の変更など）では今の休憩を残す。
    func droppingRest(startedAt date: Date) -> Workout {
        guard rest?.startedAt == date else { return self }
        var updated = self
        updated.rest = nil
        return updated
    }
}

struct GetRestTimerEnabledUseCase: Sendable {
    private let setting: RestTimerSetting

    init(goals: any TrainingGoalRepository) {
        setting = RestTimerSetting(goals: goals)
    }

    func execute() async -> Bool {
        await setting.isEnabled()
    }
}

struct SetRestTimerEnabledUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    func execute(_ isEnabled: Bool) async {
        await goals.saveRestTimerEnabled(isEnabled)
    }
}

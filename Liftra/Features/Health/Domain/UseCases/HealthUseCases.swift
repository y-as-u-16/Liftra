import Foundation

struct GetHealthAccessStatusUseCase: Sendable {
    private let health: any HealthDataRepository

    init(health: any HealthDataRepository) {
        self.health = health
    }

    func execute() async -> HealthAccessStatus {
        await health.accessStatus()
    }
}

struct RequestHealthAccessUseCase: Sendable {
    private let health: any HealthDataRepository

    init(health: any HealthDataRepository) {
        self.health = health
    }

    func execute() async throws {
        try await health.requestAccess()
    }
}

struct GetBodyCompositionUseCase: Sendable {
    private let health: any HealthDataRepository

    init(health: any HealthDataRepository) {
        self.health = health
    }

    func execute() async throws -> BodyComposition {
        guard await health.accessStatus() == .requested else { return .empty }
        return try await health.latestBodyComposition()
    }
}

/// トレーニングをヘルスケアへ書き出すか（Issue #65）。
struct HealthExportSetting: Sendable {
    /// ヘルスケアへ書くのは利用者の明示の同意が要るため、オンにした人だけ。
    static let isEnabledByDefault = false

    private let goals: any TrainingGoalRepository
    private let health: any HealthDataRepository

    init(goals: any TrainingGoalRepository, health: any HealthDataRepository) {
        self.goals = goals
        self.health = health
    }

    /// 設定アプリで書き込みを取り消された場合もオフとして扱う。
    func isEnabled() async -> Bool {
        let saved = await goals.isHealthExportEnabled() ?? Self.isEnabledByDefault
        return saved && health.canSaveWorkouts()
    }
}

struct GetHealthExportEnabledUseCase: Sendable {
    private let setting: HealthExportSetting

    init(goals: any TrainingGoalRepository, health: any HealthDataRepository) {
        setting = HealthExportSetting(goals: goals, health: health)
    }

    func execute() async -> Bool {
        await setting.isEnabled()
    }
}

struct SetHealthExportEnabledUseCase: Sendable {
    private let goals: any TrainingGoalRepository
    private let health: any HealthDataRepository

    init(goals: any TrainingGoalRepository, health: any HealthDataRepository) {
        self.goals = goals
        self.health = health
    }

    /// オンにするときは許可を求め、書き込みを許されたときだけオンにする。戻り値は保存後の状態。
    func execute(_ isEnabled: Bool) async throws -> Bool {
        guard isEnabled else {
            await goals.saveHealthExportEnabled(false)
            return false
        }
        try await health.requestAccess()
        let canSave = health.canSaveWorkouts()
        await goals.saveHealthExportEnabled(canSave)
        return canSave
    }
}

struct ExportWorkoutToHealthUseCase: Sendable {
    private let setting: HealthExportSetting
    private let goals: any TrainingGoalRepository
    private let health: any HealthDataRepository

    init(goals: any TrainingGoalRepository, health: any HealthDataRepository) {
        setting = HealthExportSetting(goals: goals, health: health)
        self.goals = goals
        self.health = health
    }

    /// 書き出したら true。セットを1つも終えずに終わった（取り消し扱いの）トレーニングは書かない。
    /// 失敗したら送り直しの対象に加えてから投げ直す。
    @discardableResult
    func execute(_ workout: Workout) async throws -> Bool {
        guard workout.status == .completed, workout.finishedAt != nil else { return false }
        guard await setting.isEnabled() else { return false }
        do {
            try await health.saveWorkout(workout)
        } catch {
            let pending = await goals.pendingHealthExportIDs()
            if !pending.contains(workout.id) {
                await goals.savePendingHealthExportIDs(pending + [workout.id])
            }
            throw error
        }
        return true
    }
}

/// 書き出しに失敗したトレーニングを送り直す。アプリが前面に戻るたびに呼ぶ。
struct RetryPendingHealthExportsUseCase: Sendable {
    private let setting: HealthExportSetting
    private let goals: any TrainingGoalRepository
    private let health: any HealthDataRepository
    private let workouts: any WorkoutRepository

    init(goals: any TrainingGoalRepository, health: any HealthDataRepository, workouts: any WorkoutRepository) {
        setting = HealthExportSetting(goals: goals, health: health)
        self.goals = goals
        self.health = health
        self.workouts = workouts
    }

    /// 送り直せた件数を返す。オフの間は送らずに残しておく。
    @discardableResult
    func execute() async -> Int {
        let pending = await goals.pendingHealthExportIDs()
        guard !pending.isEmpty, await setting.isEnabled() else { return 0 }
        var settled: Set<UUID> = []
        var exported = 0
        for id in pending {
            do {
                // 削除された・取り消し扱いのものは送れないので、控えから外す。
                guard let workout = try await workouts.workout(id: id), workout.status == .completed else {
                    settled.insert(id)
                    continue
                }
                try await health.saveWorkout(workout)
                settled.insert(id)
                exported += 1
            } catch {
                continue
            }
        }
        // 送り直しの間に終えたトレーニングが控えに加わっていても消さないよう、読み直して外す。
        let latest = await goals.pendingHealthExportIDs()
        await goals.savePendingHealthExportIDs(latest.filter { !settled.contains($0) })
        return exported
    }
}

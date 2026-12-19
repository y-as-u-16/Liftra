import Foundation

/// 利用者が決めるトレーニングの目標。分割の数と週の回数は別物なので、それぞれ持つ（Issue #26）。
protocol TrainingGoalRepository: Sendable {
    /// 未設定なら nil。
    func weeklyGoal() async -> Int?
    func saveWeeklyGoal(_ goal: Int) async
    /// 筋肉マップの、1部位あたり週の目安セット数（Issue #33）。未設定なら nil。
    func weeklySetTarget() async -> Int?
    func saveWeeklySetTarget(_ target: Int) async
    /// 筋肉マップで集計する直近の期間。未設定なら nil。
    func muscleMapPeriod() async -> MuscleMapPeriod?
    func saveMuscleMapPeriod(_ period: MuscleMapPeriod) async
    /// メニューを順番に回すか（Issue #39）。未設定なら nil。
    func isRotationEnabled() async -> Bool?
    func saveRotationEnabled(_ isEnabled: Bool) async
    /// 利用者が選んだ回す順番の「次」（Issue #121）。選んでいなければ nil。
    func rotationNextChoice() async -> RotationNextChoice?
    func saveRotationNextChoice(_ choice: RotationNextChoice) async
    /// セットを記録したら休憩タイマーを始めるか（Issue #56）。未設定なら nil。
    func isRestTimerEnabled() async -> Bool?
    func saveRestTimerEnabled(_ isEnabled: Bool) async
    /// 終えたトレーニングをヘルスケアへ書き出すか（Issue #65）。未設定なら nil。
    func isHealthExportEnabled() async -> Bool?
    func saveHealthExportEnabled(_ isEnabled: Bool) async
    /// ヘルスケアへの書き出しに失敗し、あとで送り直すトレーニング。ロック中は書けないため。
    func pendingHealthExportIDs() async -> [UUID]
    func savePendingHealthExportIDs(_ ids: [UUID]) async
    /// 分析の概観に出す、ピン留めした種目（Issue #84）。ピン留めした順。
    func pinnedExerciseIDs() async -> [UUID]
    func savePinnedExerciseIDs(_ ids: [UUID]) async
}

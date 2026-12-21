import Foundation

/// ヘルスケアとのやり取り。読み込み（体重・体脂肪率）と書き出し（ワークアウト）の許可は1回の画面でまとめて求める。
protocol HealthDataRepository: Sendable {
    func accessStatus() async -> HealthAccessStatus
    func requestAccess() async throws
    /// 書き出しは読み込みと違い、許可されているかを HealthKit が教えてくれる。
    func canSaveWorkouts() -> Bool
    func latestBodyComposition() async throws -> BodyComposition
    /// 同じトレーニングを何度渡されても1件だけにし、内容が変わっていれば新しい方に置き換える（Issue #124）。
    func saveWorkout(_ workout: Workout) async throws
}

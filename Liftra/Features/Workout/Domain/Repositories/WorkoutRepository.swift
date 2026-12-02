import Foundation

protocol WorkoutRepository: Sendable {
    func active() async throws -> Workout?
    /// 完了したトレーニングを新しい順に返す。中止したものは含めない。
    func recentCompleted(limit: Int) async throws -> [Workout]
    func completed(since date: Date) async throws -> [Workout]
    func latestCompleted(containing exerciseID: UUID) async throws -> Workout?

    /// 実施中のトレーニング（無ければ nil）を受け取り、変更後の値を返す transform を
    /// 読み取りから保存まで1操作で適用する。transform が投げたら何も保存しない。
    ///
    /// Siri と画面から同時に操作されても、実施中が2件になったり、取り消しと記録が
    /// 食い違ったりしないようにするための唯一の書き込み口（設計書 8.1 / 8.4）。
    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) async throws -> Result
}

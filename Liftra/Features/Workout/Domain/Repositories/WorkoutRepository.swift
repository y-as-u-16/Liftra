import Foundation

protocol WorkoutRepository: Sendable {
    func active() async throws -> Workout?
    /// 完了したトレーニングを新しい順に返す。中止したものは含めない。
    func recentCompleted(limit: Int) async throws -> [Workout]
    func completed(since date: Date) async throws -> [Workout]
    func latestCompleted(containing exerciseID: UUID) async throws -> Workout?
    /// 期間内に開始した完了済みのトレーニングを古い順に返す（履歴カレンダー・分析用）。
    func completed(in interval: DateInterval) async throws -> [Workout]
    func workout(id: UUID) async throws -> Workout?

    /// 完了済みのトレーニングを修正する。対象が無ければ false。状態と ID は変えられない
    /// （実施中に戻すのは resumeCompleted だけにし、実施中が2件にならないようにする）。
    func updateCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Bool
    /// 完了済みのトレーニングを削除する。実施中のものは消さない。消したら true。
    func deleteCompleted(id: UUID) async throws -> Bool

    /// 完了済みのトレーニングを実施中に戻す（Issue #124）。確かめてから保存するまでを1操作で行い、実施中を2件にしない。
    /// ほかに実施中があれば anotherWorkoutInProgress、対象が無ければ workoutNotFound を投げ、何も保存しない。
    func resumeCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Workout

    /// 実施中のトレーニング（無ければ nil）を受け取り、変更後の値を返す transform を
    /// 読み取りから保存まで1操作で適用する。transform が投げたら何も保存しない。
    ///
    /// Siri と画面から同時に操作されても、実施中が2件になったり、取り消しと記録が
    /// 食い違ったりしないようにするための唯一の書き込み口（設計書 8.1 / 8.4）。
    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) async throws -> Result
}

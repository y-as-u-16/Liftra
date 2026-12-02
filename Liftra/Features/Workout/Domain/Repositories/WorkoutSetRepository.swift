protocol WorkoutSetRepository: Sendable {
    func save(_ set: WorkoutSet) async throws
    func latest() async throws -> WorkoutSet?
    func recent(limit: Int) async throws -> [WorkoutSet]
    /// 最新のセットを1件削除して返す。取得と削除を1操作にするのは、Siri と画面から
    /// 同時に取り消されたときに同じセットを二重に消さないため（設計書 8.4）。
    func deleteLatest() async throws -> WorkoutSet?
}

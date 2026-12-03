import Foundation

protocol ExerciseRepository: Sendable {
    func all() async throws -> [Exercise]
    func find(ids: [UUID]) async throws -> [Exercise]
    /// 同名（正式名・エイリアス・表記揺れを含む）の種目が無ければ追加する。
    /// 重複の確認と追加を1操作にし、同時に同じ名前を追加しても1件にとどめる。
    /// - Returns: 重複して追加しなかった場合は既存の種目。追加した場合は nil。
    func insertUnlessDuplicate(_ exercise: Exercise) async throws -> Exercise?
    /// 一覧から外した種目。記録には残っているので、集計では引けるようにしておく。
    func archived() async throws -> [Exercise]
    /// - Returns: 該当する種目があり、状態を変えたか。
    func setArchived(_ isArchived: Bool, id: UUID) async throws -> Bool
    /// 利用者が選んだ休憩時間。標準種目でも同梱データの値より優先し、起動時に上書きしない。
    func setDefaultRestSeconds(_ seconds: Int, id: UUID) async throws -> Bool
    /// nil で消す。読み出しでは all() などの Exercise.note に入る。
    func setNote(_ note: String?, id: UUID) async throws -> Bool
}

extension ExerciseRepository {
    func find(id: UUID) async throws -> Exercise? {
        try await find(ids: [id]).first
    }
}

protocol BuiltInExerciseSource: Sendable {
    func load() throws -> [Exercise]
}

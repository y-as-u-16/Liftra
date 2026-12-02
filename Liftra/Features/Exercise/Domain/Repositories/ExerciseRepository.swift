import Foundation

protocol ExerciseRepository: Sendable {
    func all() async throws -> [Exercise]
    func find(ids: [UUID]) async throws -> [Exercise]
    /// 同名（正式名・エイリアス・表記揺れを含む）の種目が無ければ追加する。
    /// 重複の確認と追加を1操作にし、同時に同じ名前を追加しても1件にとどめる。
    /// - Returns: 重複して追加しなかった場合は既存の種目。追加した場合は nil。
    func insertUnlessDuplicate(_ exercise: Exercise) async throws -> Exercise?
}

extension ExerciseRepository {
    func find(id: UUID) async throws -> Exercise? {
        try await find(ids: [id]).first
    }
}

protocol BuiltInExerciseSource: Sendable {
    func load() throws -> [Exercise]
}

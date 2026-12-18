import Foundation

protocol ExerciseRepository: Sendable {
    func all() async throws -> [Exercise]
    func find(ids: [UUID]) async throws -> [Exercise]
    /// 同名（正式名・エイリアス・表記揺れを含む）の種目が無ければ追加する。
    /// 同名が非表示で残っていれば、追加せずにそれを表示に戻す（Issue #52）。
    /// 戻した種目が自作なら、名前の表記と選んだ部位を渡した種目に合わせる（Issue #73, Exercise.restored(as:musclesWereChosen:trackingTypeWasChosen:)）。
    /// 確認と追加・復帰を1操作にし、同時に同じ名前を追加しても1件にとどめる。
    /// - Parameter musclesWereChosen: 筋肉を利用者が選んだか。部位だけから補った筋肉なら false。
    /// - Parameter trackingTypeWasChosen: 記録方式を利用者が選んだか。false なら戻す種目の記録方式を残す（#111）。
    func insertUnlessDuplicate(
        _ exercise: Exercise, musclesWereChosen: Bool, trackingTypeWasChosen: Bool
    ) async throws -> ExerciseInsertOutcome
    /// 一覧から外した種目。記録には残っているので、集計では引けるようにしておく。
    func archived() async throws -> [Exercise]
    /// - Returns: 該当する種目があり、状態を変えたか。
    func setArchived(_ isArchived: Bool, id: UUID) async throws -> Bool
    /// 利用者が選んだ休憩時間。標準種目でも同梱データの値より優先し、起動時に上書きしない。
    func setDefaultRestSeconds(_ seconds: Int, id: UUID) async throws -> Bool
    /// nil で消す。読み出しでは all() などの Exercise.note に入る。
    func setNote(_ note: String?, id: UUID) async throws -> Bool
    /// 利用者が選んだ部位と効き具合（Issue #74）。標準種目でも同梱データより優先し、起動時に上書きしない。
    /// - Returns: 該当する種目があり、部位を変えたか。
    func setMuscleTargets(_ targets: [MuscleTarget], id: UUID) async throws -> Bool
    /// 利用者が選んだ記録方式（Issue #111）。標準種目でも同梱データより優先し、起動時に上書きしない。
    /// - Returns: 該当する種目があり、記録方式を変えたか。
    func setTrackingType(_ trackingType: TrackingType, id: UUID) async throws -> Bool
}

enum ExerciseInsertOutcome: Equatable, Sendable {
    case inserted
    case duplicate(Exercise)
    case restored(Exercise)
}

extension ExerciseRepository {
    func insertUnlessDuplicate(_ exercise: Exercise) async throws -> ExerciseInsertOutcome {
        try await insertUnlessDuplicate(exercise, musclesWereChosen: true, trackingTypeWasChosen: false)
    }

    func find(id: UUID) async throws -> Exercise? {
        try await find(ids: [id]).first
    }
}

protocol BuiltInExerciseSource: Sendable {
    func load() throws -> [Exercise]
}

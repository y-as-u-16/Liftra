import Foundation

/// 分割法の1日分（「胸の日」など）。ルーティンの並び順そのものが利用者の分割法になる（docs/DEVELOPMENT.md）。
struct Routine: Identifiable, Equatable, Sendable {
    static let maxNameLength = 30
    static let setCountRange: ClosedRange<Int> = 1...20

    let id: UUID
    var name: String
    var targetMuscles: [MuscleGroup]
    var exercises: [RoutineExercise]
    var sortOrder: Int

    /// 名前の前後の空白を除き、種目の並び順を振り直した値を返す。保存前に必ず通す。
    func validated() throws -> Routine {
        var routine = self
        routine.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !routine.name.isEmpty else { throw RoutineError.emptyName }
        guard routine.name.count <= Self.maxNameLength else { throw RoutineError.nameTooLong }
        guard exercises.allSatisfy({ Self.setCountRange.contains($0.setCount) }) else {
            throw RoutineError.invalidSetCount
        }
        routine.exercises = exercises.enumerated().map { index, exercise in
            var renumbered = exercise
            renumbered.sortOrder = index
            return renumbered
        }
        return routine
    }

    /// 分割法の次の日。直前に行った日の次を返し、最後の日の次は最初に戻る。
    static func next(after lastRoutineID: UUID?, in routines: [Routine]) -> Routine? {
        let ordered = routines.sorted { $0.sortOrder < $1.sortOrder }
        guard let lastRoutineID, let index = ordered.firstIndex(where: { $0.id == lastRoutineID }) else {
            return ordered.first
        }
        return ordered[(index + 1) % ordered.count]
    }
}

struct RoutineExercise: Identifiable, Equatable, Sendable {
    let id: UUID
    let exerciseID: UUID
    var setCount: Int
    var targetWeightKg: Double?
    var targetReps: Int?
    var restSeconds: Int?
    var sortOrder: Int
}

enum RoutineError: Error, Equatable, Sendable {
    case emptyName
    case nameTooLong
    case invalidSetCount
    case routineNotFound
}

protocol RoutineRepository: Sendable {
    func all() async throws -> [Routine]
    func find(id: UUID) async throws -> Routine?
    /// 同じ ID があれば更新し、無ければ末尾に追加する。
    func save(_ routine: Routine) async throws
    func delete(id: UUID) async throws
    /// 渡した ID の順に並び順を振り直す。
    func reorder(ids: [UUID]) async throws
    /// ひな形から作るときに、今のルーティンをすべて置き換える。
    func replaceAll(with routines: [Routine]) async throws
}

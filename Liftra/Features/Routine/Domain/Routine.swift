import Foundation

/// 分割法の1日分のメニュー（「胸の日」など）。回す順番は別に持つ（SplitRotation）。
struct Routine: Identifiable, Equatable, Sendable {
    static let maxNameLength = 30
    static let setCountRange: ClosedRange<Int> = 1...20
    static let targetRepsRange: ClosedRange<Int> = 1...50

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
        guard exercises.allSatisfy({ $0.targetReps.map(Self.targetRepsRange.contains) ?? true }) else {
            throw RoutineError.invalidTargetReps
        }
        guard exercises.allSatisfy({ $0.restSeconds.map(RestTimer.allowedSeconds.contains) ?? true }) else {
            throw RoutineError.invalidRestSeconds
        }
        routine.exercises = exercises.enumerated().map { index, exercise in
            var renumbered = exercise
            renumbered.sortOrder = index
            return renumbered
        }
        return routine
    }
}

extension Routine {
    /// 種目の行も ID を振り直す。同じ ID を共有すると、複製を編集したときに元のメニューの行まで書き換わる。
    func duplicated(named name: String) -> Routine {
        Routine(
            id: UUID(),
            name: name,
            targetMuscles: targetMuscles,
            exercises: exercises.map { exercise in
                RoutineExercise(
                    id: UUID(),
                    exerciseID: exercise.exerciseID,
                    setCount: exercise.setCount,
                    targetWeightKg: exercise.targetWeightKg,
                    targetReps: exercise.targetReps,
                    restSeconds: exercise.restSeconds,
                    sortOrder: exercise.sortOrder
                )
            },
            sortOrder: sortOrder
        )
    }

    /// 「胸の日 コピー」、使われていれば「胸の日 コピー 2」…。名前の上限を超える分は元の名前を詰める。
    static func copyName(of name: String, label: String, taken: Set<String>) -> String {
        var number = 1
        while true {
            let suffix = number == 1 ? " \(label)" : " \(label) \(number)"
            let base = name.prefix(max(0, maxNameLength - suffix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let candidate = base + suffix
            if !taken.contains(candidate) { return candidate }
            number += 1
        }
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
    case invalidTargetReps
    case invalidRestSeconds
    case routineNotFound
}

protocol RoutineRepository: Sendable {
    func all() async throws -> [Routine]
    func find(id: UUID) async throws -> Routine?
    /// 同じ ID があれば更新し、無ければ末尾に追加する。
    func save(_ routine: Routine) async throws
    /// 読み取りから保存までを1操作で行う。無ければ routineNotFound。
    func update(id: UUID, _ transform: @Sendable (Routine) throws -> Routine) async throws
    func delete(id: UUID) async throws
    /// 渡した ID の順に並び順を振り直す。
    func reorder(ids: [UUID]) async throws
    /// ひな形から作るときに、今のルーティンをすべて置き換える。回す順番もメニューの並びに戻す。
    func replaceAll(with routines: [Routine]) async throws
    /// 回す順番（メニューの ID の並び）。決めていなければメニューの並び順。
    func rotation() async throws -> [UUID]
    /// 回す順番を置き換える。空にするとメニューの並び順に戻る。
    func saveRotation(_ routineIDs: [UUID]) async throws
}

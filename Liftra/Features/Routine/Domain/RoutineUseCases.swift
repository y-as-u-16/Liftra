import Foundation

struct GetRoutinesUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute() async throws -> [Routine] {
        try await routines.all()
    }
}

struct SaveRoutineUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(_ routine: Routine) async throws -> Routine {
        let validated = try routine.validated()
        try await routines.save(validated)
        return validated
    }
}

struct DeleteRoutineUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(id: UUID) async throws {
        try await routines.delete(id: id)
    }
}

struct ReorderRoutinesUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(ids: [UUID]) async throws {
        try await routines.reorder(ids: ids)
    }
}

/// ひな形（2分割・PPL など）から分割法を作る。今のルーティンはすべて置き換える。
struct ApplySplitTemplateUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(_ template: [Routine]) async throws -> [Routine] {
        let validated = try template.enumerated().map { index, routine in
            var ordered = routine
            ordered.sortOrder = index
            return try ordered.validated()
        }
        try await routines.replaceAll(with: validated)
        return validated
    }
}

/// 分割法の全体（メニューと回す順番）と、次に行う位置。
struct GetSplitUseCase: Sendable {
    /// 自由開始の記録も件数に入るので、メニューから行った日が十分に残るよう多めに読む。
    static let lookback = 100

    private let routines: any RoutineRepository
    private let workouts: any WorkoutRepository

    init(routines: any RoutineRepository, workouts: any WorkoutRepository) {
        self.routines = routines
        self.workouts = workouts
    }

    func execute() async throws -> Split {
        let all = try await routines.all()
        guard !all.isEmpty else { return .empty }
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let resolved = try await routines.rotation().compactMap { byID[$0] }
        // 消したメニューの枠しか残っていなければ、メニューの並びで回す（「次」が消えないように）。
        let rotation = resolved.isEmpty ? all : resolved
        // ルーティン無しで記録した日や、削除したルーティンで行った日は SplitRotation の側で飛ばす。
        let history = try await workouts.recentCompleted(limit: Self.lookback).compactMap(\.routineID)
        return Split(
            routines: all,
            rotation: rotation,
            nextIndex: SplitRotation.nextIndex(in: rotation.map(\.id), history: history)
        )
    }
}

/// 回す順番を保存する。消したメニューを指す枠は捨てる。
struct SaveRotationUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(_ routineIDs: [UUID]) async throws {
        let known = Set(try await routines.all().map(\.id))
        try await routines.saveRotation(routineIDs.filter(known.contains))
    }
}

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

/// ホームの「次は背中の日」。直近にルーティンから行ったトレーニングの、次の日を返す。
struct GetNextRoutineUseCase: Sendable {
    static let lookback = 30

    private let routines: any RoutineRepository
    private let workouts: any WorkoutRepository

    init(routines: any RoutineRepository, workouts: any WorkoutRepository) {
        self.routines = routines
        self.workouts = workouts
    }

    func execute() async throws -> Routine? {
        let all = try await routines.all()
        guard !all.isEmpty else { return nil }
        let ids = Set(all.map(\.id))
        // ルーティン無しで記録した日や、削除したルーティンで行った日は飛ばして、その前を見る。
        let last = try await workouts.recentCompleted(limit: Self.lookback)
            .compactMap(\.routineID)
            .first { ids.contains($0) }
        return Routine.next(after: last, in: all)
    }
}

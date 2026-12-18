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

/// 少しだけ種目を変えた日（胸の日 A／B など）を作れるよう、メニューを複製する（Issue #108）。
/// 新しいメニューと同じく最後に足す。元の直後に挟むと、順番を決めていない人は並びがそのまま回す順番なので「次」が変わる。
struct DuplicateRoutineUseCase: Sendable {
    private let routines: any RoutineRepository

    init(routines: any RoutineRepository) {
        self.routines = routines
    }

    func execute(_ original: Routine, copyLabel: String) async throws -> Routine {
        let all = try await routines.all()
        guard let source = all.first(where: { $0.id == original.id }) else { throw RoutineError.routineNotFound }
        let name = Routine.copyName(of: source.name, label: copyLabel, taken: Set(all.map(\.name)))
        let copy = try source.duplicated(named: name).validated()
        try await routines.save(copy)
        return copy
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
    private let goals: (any TrainingGoalRepository)?

    /// goals が無いときは回す設定として扱う。
    init(routines: any RoutineRepository, workouts: any WorkoutRepository, goals: (any TrainingGoalRepository)? = nil) {
        self.routines = routines
        self.workouts = workouts
        self.goals = goals
    }

    func execute() async throws -> Split {
        let isRotationEnabled = await goals?.isRotationEnabled() ?? true
        let all = try await routines.all()
        guard !all.isEmpty else { return Split(routines: [], rotation: [], isRotationEnabled: isRotationEnabled, nextIndex: nil) }
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let resolved = try await routines.rotation().compactMap { byID[$0] }
        // 消したメニューの枠しか残っていなければ、メニューの並びで回す（「次」が消えないように）。
        let rotation = resolved.isEmpty ? all : resolved
        // ルーティン無しで記録した日や、削除したルーティンで行った日は SplitRotation の側で飛ばす。
        let recent = try await workouts.recentCompleted(limit: Self.lookback)
        let lastPerformed = recent.reduce(into: [UUID: Date]()) { dates, workout in
            guard let routineID = workout.routineID else { return }
            dates[routineID] = max(dates[routineID] ?? workout.startedAt, workout.startedAt)
        }
        return Split(
            routines: all,
            rotation: rotation,
            isRotationEnabled: isRotationEnabled,
            nextIndex: SplitRotation.nextIndex(in: rotation.map(\.id), history: recent.compactMap(\.routineID)),
            lastPerformedDates: lastPerformed,
            coversAllHistory: recent.count < Self.lookback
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

/// メニューを順番に回すかを切り替える（Issue #39）。回さない人には「次」も順番の編集も要らない。
struct SetRotationEnabledUseCase: Sendable {
    private let goals: any TrainingGoalRepository

    init(goals: any TrainingGoalRepository) {
        self.goals = goals
    }

    func execute(_ isEnabled: Bool) async {
        await goals.saveRotationEnabled(isEnabled)
    }
}

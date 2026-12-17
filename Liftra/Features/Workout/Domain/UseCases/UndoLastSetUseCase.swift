struct UndoLastSetUseCase: Sendable {
    private let workouts: any WorkoutRepository

    init(workouts: any WorkoutRepository) {
        self.workouts = workouts
    }

    /// 実施中トレーニングの直前のセットだけを取り消す。終了したトレーニングは変えない。
    func execute() async throws -> LoggedSet {
        try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noSetToUndo }
            return try active.removingLastSet()
        }
    }

    /// 操作した時点の直前のセットを取り消す。操作の後に記録したセットは消さない。
    func execute(operation: RemoteOperation) async throws -> LoggedSet {
        try await workouts.update(for: operation) { try $0.removingLastSet(asOf: operation.issuedAt) }
    }
}

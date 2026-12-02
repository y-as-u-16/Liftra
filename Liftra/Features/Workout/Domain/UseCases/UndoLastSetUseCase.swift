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
}

/// 直前に記録した種目を「今の種目」とみなし、重量と回数だけで記録する。
/// Siri が1回の発話で種目・重量・回数を取りきれない場合の代替手段（設計書 4.6）。
struct LogCurrentExerciseSetUseCase: Sendable {
    private let sets: any WorkoutSetRepository
    private let logSet: LogSetUseCase

    init(sets: any WorkoutSetRepository, logSet: LogSetUseCase) {
        self.sets = sets
        self.logSet = logSet
    }

    func execute(weightKg: Double, reps: Int, source: RecordSource) async throws -> WorkoutSet {
        guard let current = try await sets.latest() else { throw WorkoutError.noPreviousSet }
        return try await logSet.execute(
            exerciseID: current.exerciseID,
            weightKg: weightKg,
            reps: reps,
            source: source
        )
    }
}

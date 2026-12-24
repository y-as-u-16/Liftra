import Foundation

/// 共有する画像の中身を組み立てる（Issue #131）。終えた直後のまとめからも、過去の記録からも同じものを使う。
struct GetWorkoutShareUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository

    init(workouts: any WorkoutRepository, exercises: any ExerciseRepository) {
        self.workouts = workouts
        self.exercises = exercises
    }

    func execute(id: UUID) async throws -> WorkoutShare {
        guard let workout = try await workouts.workout(id: id), workout.isShareable else {
            throw WorkoutError.workoutNotFound
        }
        let earlier = try await workouts.completed(in: DateInterval(start: .distantPast, end: workout.startedAt))
        // 一覧から外した種目も、記録には残っていて部位を塗るのに要る。
        let known = try await exercises.all() + exercises.archived()
        return WorkoutShare(workout: workout, history: earlier, exercises: known)
    }
}

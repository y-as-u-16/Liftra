import Foundation

/// 終了したトレーニングを、同じ1件のまま続きから記録できるようにする（Issue #124）。
struct ResumeWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.now = now
    }

    /// いちばん新しい記録だけを対象にする。古い記録に足すと、あとの記録と時間が重なり、前回の記録の順番も狂うため。
    func isAvailable(for workout: Workout) async throws -> Bool {
        guard workout.canResume(at: now()) else { return false }
        return try await workouts.recentCompleted(limit: 1).first?.id == workout.id
    }

    /// すでに続きを始めていれば、それをそのまま返す。
    /// - Parameter plan: 終える直前の内容。まとめ画面から戻るときだけ渡す。
    func execute(id: UUID, restoring plan: Workout? = nil) async throws -> Workout {
        if let active = try await workouts.active() {
            guard active.id == id else { throw WorkoutError.anotherWorkoutInProgress }
            return active
        }
        guard let workout = try await workouts.workout(id: id), workout.status == .completed else {
            throw WorkoutError.workoutNotFound
        }
        guard try await isAvailable(for: workout) else { throw WorkoutError.workoutNotResumable }
        let date = now()
        return try await workouts.resumeCompleted(id: id) { try $0.resumed(at: date, restoring: plan) }
    }
}

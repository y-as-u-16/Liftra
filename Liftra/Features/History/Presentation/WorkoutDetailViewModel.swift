import Foundation
import Observation

/// トレーニング詳細（docs/ui-spec-phase4.md 3.3）。編集は次回で、今回は読むことと削除だけ。
@MainActor
@Observable
final class WorkoutDetailViewModel: Identifiable {
    let id: UUID
    private(set) var workout: Workout?
    /// セット ID → 更新した自己ベストの種類。
    private(set) var recordMarks: [UUID: Set<PersonalRecordKind>] = [:]
    private(set) var isDeleted = false
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies

    init(id: UUID, dependencies: AppDependencies) {
        self.id = id
        self.dependencies = dependencies
    }

    func load() async {
        do {
            guard let workout = try await dependencies.getWorkout.execute(id: id) else {
                throw WorkoutError.workoutNotFound
            }
            let earlier = try await dependencies.getCompletedWorkouts.execute(before: workout.startedAt)
            let bodyweight = try await Self.bodyweightExerciseIDs(dependencies: dependencies)
            self.workout = workout
            recordMarks = PersonalRecords.marks(for: workout, history: earlier) { bodyweight.contains($0) }
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func delete() async {
        do {
            try await dependencies.deleteWorkout.execute(id: id)
            isDeleted = true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    static func bodyweightExerciseIDs(dependencies: AppDependencies) async throws -> Set<UUID> {
        Set(try await dependencies.getExercises.allIncludingArchived().filter { $0.equipment == .bodyweight }.map(\.id))
    }
}

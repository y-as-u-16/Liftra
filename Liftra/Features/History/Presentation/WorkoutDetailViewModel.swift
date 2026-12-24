import Foundation
import Observation

/// トレーニング詳細（docs/ui-spec-phase4.md 3.3）。読むことと削除のほか、終えたばかりなら続きから記録できる（Issue #124）。
@MainActor
@Observable
final class WorkoutDetailViewModel: Identifiable {
    let id: UUID
    private(set) var workout: Workout?
    /// セット ID → 更新した自己ベストの種類。
    private(set) var recordMarks: [UUID: Set<PersonalRecordKind>] = [:]
    private(set) var isDeleted = false
    /// 続きから記録できるか。できない古い記録には入口を出さない。
    private(set) var canResume = false
    private(set) var isBusy = false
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
            canResume = try await dependencies.resumeWorkout.isAvailable(for: workout)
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

    func makeShare() -> WorkoutShareViewModel {
        WorkoutShareViewModel(workoutID: id, dependencies: dependencies)
    }

    /// 続きを始めたら true。呼び出し側はそのとき記録画面を開く。
    func resume() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            _ = try await dependencies.resumeWorkout.execute(id: id)
            return true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
            return false
        }
    }

    static func bodyweightExerciseIDs(dependencies: AppDependencies) async throws -> Set<UUID> {
        Set(try await dependencies.getExercises.allIncludingArchived().filter { $0.equipment == .bodyweight }.map(\.id))
    }
}

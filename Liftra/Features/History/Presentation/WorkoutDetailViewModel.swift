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
    /// 種目 ID → 重量の意味。補助つき種目を総重量と推定1RMから外すため。
    private var weightMeanings: [UUID: WeightMeaning] = [:]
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
            let meanings = try await Self.weightMeanings(dependencies: dependencies)
            weightMeanings = meanings
            self.workout = workout
            recordMarks = PersonalRecords.marks(for: workout, history: earlier) { meanings[$0] ?? .lifted }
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

    func weightMeaning(of exerciseID: UUID) -> WeightMeaning {
        weightMeanings[exerciseID] ?? .lifted
    }

    static func weightMeanings(dependencies: AppDependencies) async throws -> [UUID: WeightMeaning] {
        let exercises = try await dependencies.getExercises.allIncludingArchived()
        return Dictionary(exercises.map { ($0.id, $0.weightMeaning) }, uniquingKeysWith: { first, _ in first })
    }
}

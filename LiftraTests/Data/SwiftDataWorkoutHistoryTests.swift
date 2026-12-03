import Foundation
import SwiftData
import Testing
@testable import Liftra

/// 履歴画面のための、完了済みトレーニングの読み書き。
struct SwiftDataWorkoutHistoryTests {
    private let day: TimeInterval = 86_400

    private func makeRepository() throws -> (SwiftDataWorkoutRepository, ModelContainer) {
        let container = try LiftraModelContainer.make(inMemory: true)
        return (SwiftDataWorkoutRepository(modelContainer: container), container)
    }

    private func saveCompleted(daysLater days: Double, to repository: SwiftDataWorkoutRepository) async throws -> Workout {
        let finished = Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(days * day),
            plan: [(.benchPress, [(75, 4), (77.5, 3)])],
            finished: true
        )
        var draft = finished
        draft.status = .inProgress
        draft.finishedAt = nil
        let inProgress = draft
        try await repository.updateActive { _ in (inProgress, ()) }
        try await repository.updateActive { _ in (finished, ()) }
        return finished
    }

    @Test func 期間を指定して完了したトレーニングを古い順に読める() async throws {
        let (repository, _) = try makeRepository()
        let first = try await saveCompleted(daysLater: 0, to: repository)
        let second = try await saveCompleted(daysLater: 1, to: repository)
        _ = try await saveCompleted(daysLater: 5, to: repository)

        let found = try await repository.completed(
            in: DateInterval(start: FixedClock.date, end: FixedClock.date.addingTimeInterval(2 * day))
        )

        #expect(found.map(\.id) == [first.id, second.id])
    }

    @Test func IDを指定して1件読める() async throws {
        let (repository, _) = try makeRepository()
        let saved = try await saveCompleted(daysLater: 0, to: repository)

        #expect(try await repository.workout(id: saved.id) == saved)
        #expect(try await repository.workout(id: UUID()) == nil)
    }

    @Test func 完了したトレーニングを削除するとセットも消える() async throws {
        let (repository, container) = try makeRepository()
        let saved = try await saveCompleted(daysLater: 0, to: repository)

        #expect(try await repository.deleteCompleted(id: saved.id))
        #expect(try await repository.workout(id: saved.id) == nil)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutSetModel>()) == 0)
    }

    @Test func 実施中や存在しないトレーニングは削除しない() async throws {
        let (repository, _) = try makeRepository()
        let active = Workout.fixture()
        try await repository.updateActive { _ in (active, ()) }

        #expect(try await repository.deleteCompleted(id: active.id) == false)
        #expect(try await repository.deleteCompleted(id: UUID()) == false)
        #expect(try await repository.active()?.id == active.id)
    }

    @Test func 完了したトレーニングのセットを修正できる() async throws {
        let (repository, _) = try makeRepository()
        let saved = try await saveCompleted(daysLater: 0, to: repository)
        let setID = try #require(saved.exercises.first?.sets.first?.id)

        let updated = try await repository.updateCompleted(id: saved.id) { workout in
            var copy = workout
            copy.exercises[0].sets[0].weightKg = 80
            return copy
        }

        #expect(updated)
        let reloaded = try #require(try await repository.workout(id: saved.id))
        #expect(reloaded.exercises.first?.sets.first { $0.id == setID }?.weightKg == 80)
        #expect(reloaded.status == .completed)
    }

    @Test func 修正で状態やIDを変えることはできない() async throws {
        let (repository, _) = try makeRepository()
        let saved = try await saveCompleted(daysLater: 0, to: repository)

        await #expect(throws: WorkoutRepositoryError.self) {
            try await repository.updateCompleted(id: saved.id) { workout in
                var copy = workout
                copy.status = .inProgress
                return copy
            }
        }
        #expect(try await repository.workout(id: saved.id)?.status == .completed)
    }
}

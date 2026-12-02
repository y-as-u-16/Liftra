import Foundation
import SwiftData
import Testing
@testable import Liftra

// 設計書 8.4。Siri と画面から同時に操作されても、記録が壊れないことを確かめる。
struct RepositoryConcurrencyTests {
    @Test func 取り消しを同時に実行しても同じセットを二重に消さない() async throws {
        let repository = SwiftDataWorkoutSetRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
        let count = 20
        for index in 0..<count {
            try await repository.save(.fixture(reps: index + 1, completedAt: Date(timeIntervalSince1970: Double(index))))
        }

        let removedIDs = try await withThrowingTaskGroup(of: UUID?.self) { group in
            for _ in 0..<(count + 5) {
                group.addTask { try await repository.deleteLatest()?.id }
            }
            return try await group.reduce(into: [UUID]()) { ids, id in
                if let id { ids.append(id) }
            }
        }

        #expect(removedIDs.count == count)
        #expect(Set(removedIDs).count == count)
        #expect(try await repository.latest() == nil)
    }

    @Test func 標準種目の投入が同時に呼ばれても二重にならない() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat])
        )

        let counts = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<10 {
                group.addTask { try await repository.all().count }
            }
            return try await group.reduce(into: [Int]()) { $0.append($1) }
        }

        #expect(counts.allSatisfy { $0 == 2 })
        #expect(try await repository.all().count == 2)
    }

    @Test func 重量の欠けた行は記録として扱わず取り消しの対象にもしない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let repository = SwiftDataWorkoutSetRepository(modelContainer: container)
        let valid = WorkoutSet.fixture(completedAt: Date(timeIntervalSince1970: 100))
        try await repository.save(valid)

        let context = ModelContext(container)
        let broken = WorkoutSetModel(set: .fixture(completedAt: Date(timeIntervalSince1970: 200)))
        broken.weightKg = nil
        context.insert(broken)
        try context.save()

        #expect(try await repository.latest() == valid)
        #expect(try await repository.deleteLatest() == valid)
        #expect(try await repository.deleteLatest() == nil)
    }
}

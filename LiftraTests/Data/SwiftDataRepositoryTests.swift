import Foundation
import Testing
@testable import Liftra

struct SwiftDataWorkoutSetRepositoryTests {
    private func makeRepository() throws -> SwiftDataWorkoutSetRepository {
        SwiftDataWorkoutSetRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
    }

    @Test func 保存したセットを新しい順に読み出せる() async throws {
        let repository = try makeRepository()
        let older = WorkoutSet.fixture(reps: 1, completedAt: Date(timeIntervalSince1970: 100))
        let newer = WorkoutSet.fixture(reps: 2, source: .siri, completedAt: Date(timeIntervalSince1970: 200))

        try await repository.save(older)
        try await repository.save(newer)

        #expect(try await repository.recent(limit: 10) == [newer, older])
        #expect(try await repository.latest() == newer)
    }

    @Test func 最新のセットだけを削除する() async throws {
        let repository = try makeRepository()
        let older = WorkoutSet.fixture(reps: 1, completedAt: Date(timeIntervalSince1970: 100))
        let newer = WorkoutSet.fixture(reps: 2, completedAt: Date(timeIntervalSince1970: 200))
        try await repository.save(older)
        try await repository.save(newer)

        let removed = try await repository.deleteLatest()

        #expect(removed == newer)
        #expect(try await repository.recent(limit: 10) == [older])
    }

    @Test func 空のときの削除は何もしない() async throws {
        let repository = try makeRepository()

        #expect(try await repository.deleteLatest() == nil)
    }

    // 設計書 8.4。Siri と画面から同時に保存されても、取りこぼしなく全件残ることを確かめる。
    @Test func 同時に保存しても全件残る() async throws {
        let repository = try makeRepository()
        let count = 50

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<count {
                group.addTask {
                    try await repository.save(
                        .fixture(reps: index + 1, completedAt: Date(timeIntervalSince1970: Double(index)))
                    )
                }
            }
            try await group.waitForAll()
        }

        #expect(try await repository.recent(limit: count + 10).count == count)
    }
}

struct SwiftDataExerciseRepositoryTests {
    @Test func 初回アクセスで標準種目を投入する() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat])
        )

        let all = try await repository.all()

        #expect(all.compactMap(\.masterKey).sorted() == ["barbell_bench_press", "barbell_squat"])
    }

    @Test func 標準種目は二重に投入しない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let builtIns = StubBuiltInExerciseSource(exercises: [.benchPress])
        _ = try await SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns).all()

        let secondLaunch = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        let all = try await secondLaunch.all()

        #expect(all.count == 1)
    }

    @Test func 追加した種目をIDで引ける() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [])
        )
        let custom = Exercise.fixture(ja: "ケーブルフライ", isCustom: true)

        try await repository.insert(custom)

        #expect(try await repository.find(ids: [custom.id]) == [custom])
        #expect(try await repository.find(ids: [UUID()]).isEmpty)
    }
}

struct BundledExerciseCatalogTests {
    @Test func 同梱の種目マスタを読み込める() throws {
        let exercises = try BundledExerciseCatalog().load()

        #expect(exercises.count >= 10)
        #expect(exercises.allSatisfy { $0.masterKey != nil && !$0.isCustom })
        #expect(exercises.allSatisfy { $0.names["ja"] != nil && $0.names["en"] != nil })
        let keys = exercises.compactMap(\.masterKey)
        #expect(Set(keys).count == keys.count)
    }
}

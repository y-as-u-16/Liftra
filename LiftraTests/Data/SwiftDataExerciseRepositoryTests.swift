import Foundation
import SwiftData
import Testing
@testable import Liftra

struct SwiftDataExerciseRepositoryTests {
    private func makeRepository(builtIns: [Exercise] = []) throws -> SwiftDataExerciseRepository {
        SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: builtIns)
        )
    }

    @Test func 初回アクセスで標準種目を投入し属性も保存する() async throws {
        let repository = try makeRepository(builtIns: [.benchPress, .squat])

        let all = try await repository.all()

        #expect(all.compactMap(\.masterKey).sorted() == ["barbell_bench_press", "barbell_squat"])
        let squat = try #require(all.first { $0.masterKey == "barbell_squat" })
        #expect(squat.muscleGroup == .quadriceps)
        #expect(squat.defaultRestSeconds == 240)
    }

    @Test func アップデートで同梱に足した標準種目は既存の端末にも入り非表示の種目は戻さない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let before = SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )
        _ = try await before.all()
        #expect(try await before.setArchived(true, id: Exercise.benchPress.id))

        let updated = SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat])
        )

        #expect(try await updated.all().map(\.id) == [Exercise.squat.id])
        #expect(try await updated.archived().map(\.id) == [Exercise.benchPress.id])
    }

    @Test func 非表示にした標準種目は起動し直しても非表示のままで戻せる() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let builtIns = StubBuiltInExerciseSource(exercises: [.benchPress, .squat])
        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        _ = try await repository.all()

        #expect(try await repository.setArchived(true, id: Exercise.benchPress.id))
        #expect(try await !repository.setArchived(true, id: Exercise.benchPress.id))
        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)

        #expect(try await relaunched.all().map(\.id) == [Exercise.squat.id])
        #expect(try await relaunched.archived().map(\.id) == [Exercise.benchPress.id])
        #expect(try await relaunched.setArchived(false, id: Exercise.benchPress.id))
        #expect(try await relaunched.archived().isEmpty)
        #expect(try await !relaunched.setArchived(true, id: UUID()))
    }

    @Test func 選んだ休憩時間は起動し直しても同梱の値に戻らない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let builtIns = StubBuiltInExerciseSource(exercises: [.squat])
        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)
        _ = try await repository.all()

        #expect(try await repository.setDefaultRestSeconds(75, id: Exercise.squat.id))
        #expect(try await !repository.setDefaultRestSeconds(75, id: Exercise.squat.id))
        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)

        #expect(try await relaunched.all().first?.defaultRestSeconds == 75)
    }

    @Test func 標準種目は二重に投入しない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let builtIns = StubBuiltInExerciseSource(exercises: [.benchPress])
        _ = try await SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns).all()

        let secondLaunch = SwiftDataExerciseRepository(modelContainer: container, builtIns: builtIns)

        #expect(try await secondLaunch.all().count == 1)
    }

    @Test func 投入済みの標準種目に後から足した休憩時間を補う() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let withoutRest = Exercise.fixture(id: Exercise.benchPress.id, masterKey: "barbell_bench_press", ja: "ベンチプレス")
        _ = try await SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [withoutRest])
        ).all()

        let updated = Exercise.fixture(masterKey: "barbell_bench_press", ja: "ベンチプレス", defaultRestSeconds: 90)
        let nextLaunch = SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [updated])
        )

        let all = try await nextLaunch.all()
        #expect(all.count == 1)
        #expect(all.first?.defaultRestSeconds == 90)
    }

    @Test func 別の種目に移した別名は投入済みの標準種目からも外れ記録のつながるIDは変わらない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let old = Exercise.fixture(masterKey: "incline_dumbbell_press", ja: "インクラインダンベルプレス", aliases: ["インクライン", "インクラインベンチプレス"])
        _ = try await SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [old])
        ).all()

        let dumbbell = Exercise.fixture(masterKey: "incline_dumbbell_press", ja: "インクラインダンベルプレス", aliases: ["インクライン"])
        let barbell = Exercise.fixture(masterKey: "incline_bench_press", ja: "インクラインベンチプレス")
        let updated = SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [dumbbell, barbell])
        )

        let all = try await updated.all()
        #expect(all.first { $0.masterKey == "incline_dumbbell_press" }?.id == old.id)
        #expect(ExerciseMatcher.search(all, query: "インクラインベンチプレス").map(\.masterKey) == ["incline_bench_press"])
    }

    @Test func 同梱に足した種目と同じ名前の自作種目はそのまま残り検索でも先に出る() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let before = SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: []))
        let custom = Exercise.fixture(ja: "インクラインベンチプレス", muscleGroup: .chest, isCustom: true)
        #expect(try await before.insertUnlessDuplicate(custom) == .inserted)

        let barbell = Exercise.fixture(masterKey: "incline_bench_press", ja: "インクラインベンチプレス", muscleGroup: .chest)
        let updated = SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: [barbell]))

        let all = try await updated.all()
        #expect(all.first { $0.id == custom.id } == custom)
        #expect(ExerciseMatcher.search(all, query: "インクラインベンチプレス").map(\.id) == [custom.id, barbell.id])
    }

    @Test func 標準種目の投入が同時に呼ばれても二重にならない() async throws {
        let repository = try makeRepository(builtIns: [.benchPress, .squat])

        let counts = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<10 {
                group.addTask { try await repository.all().count }
            }
            return try await group.reduce(into: [Int]()) { $0.append($1) }
        }

        #expect(counts.allSatisfy { $0 == 2 })
    }

    @Test func 追加した種目をIDで引ける() async throws {
        let repository = try makeRepository()
        let custom = Exercise.fixture(ja: "ケーブルフライ", isCustom: true)

        #expect(try await repository.insertUnlessDuplicate(custom) == .inserted)

        #expect(try await repository.find(ids: [custom.id]) == [custom])
        #expect(try await repository.find(ids: [UUID()]).isEmpty)
    }

    @Test func 同名の種目は追加せず既存の種目を返す() async throws {
        let repository = try makeRepository(builtIns: [.benchPress])

        let outcome = try await repository.insertUnlessDuplicate(.fixture(ja: "べんち", isCustom: true))

        guard case .duplicate(let existing) = outcome else {
            Issue.record("同名なのに重複扱いになっていません: \(outcome)")
            return
        }
        #expect(existing.masterKey == "barbell_bench_press")
        #expect(try await repository.all().count == 1)
    }

    @Test func 非表示の同名の種目があれば追加せず表示に戻す() async throws {
        let repository = try makeRepository(builtIns: [.benchPress])
        let hidden = try #require(try await repository.all().first)
        _ = try await repository.setArchived(true, id: hidden.id)

        let outcome = try await repository.insertUnlessDuplicate(.fixture(ja: "べんち", isCustom: true))

        #expect(outcome == .restored(hidden))
        #expect(try await repository.all().map(\.id) == [hidden.id])
        #expect(try await repository.archived().isEmpty)
    }

    @Test func 表示中と非表示の両方に同名があれば重複として扱い非表示は戻さない() async throws {
        let twin = Exercise.fixture(masterKey: "smith_bench_press", ja: "ベンチプレス", en: "Smith Bench Press", aliases: [], muscleGroup: .chest)
        let repository = try makeRepository(builtIns: [.benchPress, twin])
        let hidden = try #require(try await repository.all().first { $0.masterKey == twin.masterKey })
        _ = try await repository.setArchived(true, id: hidden.id)

        let outcome = try await repository.insertUnlessDuplicate(.fixture(ja: "ベンチプレス", isCustom: true))

        guard case .duplicate = outcome else {
            Issue.record("表示中に同名があるのに重複扱いになっていません: \(outcome)")
            return
        }
        #expect(try await repository.archived().map(\.id) == [hidden.id])
        #expect(try await repository.all().count == 1)
    }

    @Test func 同じ名前を同時に追加しても1件だけになる() async throws {
        let repository = try makeRepository()

        let results = try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try await repository.insertUnlessDuplicate(.fixture(ja: "ケーブルフライ", isCustom: true)) == .inserted
                }
            }
            return try await group.reduce(into: [Bool]()) { $0.append($1) }
        }

        #expect(results.filter { $0 }.count == 1)
        #expect(try await repository.all().count == 1)
    }
}

struct BundledExerciseCatalogTests {
    @Test func 同梱の種目マスタを部位や器具まで読み込める() throws {
        let exercises = try BundledExerciseCatalog().load()

        #expect(exercises.count >= 10)
        #expect(exercises.allSatisfy { $0.masterKey != nil && !$0.isCustom })
        #expect(exercises.allSatisfy { $0.names["ja"] != nil && $0.names["en"] != nil })
        #expect(exercises.allSatisfy { $0.muscleGroup != .other })
        let keys = exercises.compactMap(\.masterKey)
        #expect(Set(keys).count == keys.count)
    }

    @Test func 同梱の種目どうしで名前や別名が重ならない() throws {
        let exercises = try BundledExerciseCatalog().load()
        let owners = exercises.flatMap { exercise in
            Set(exercise.searchTerms.map(ExerciseMatcher.normalize)).map { ($0, exercise.masterKey) }
        }

        let shared = Dictionary(grouping: owners, by: \.0).filter { $0.value.count > 1 }.keys

        // 「カール」はバーベルとダンベルのどちらで呼ぶ人もいるため、両方に残している。
        #expect(Set(shared) == [ExerciseMatcher.normalize("カール"), ExerciseMatcher.normalize("Curl")])
    }
}

struct LiftraSchemaTests {
    @Test func スキーマは古い版を残して版を足す() throws {
        #expect(LiftraSchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(LiftraSchemaV1.models.count == 6)
        #expect(LiftraSchemaV2.versionIdentifier == Schema.Version(2, 0, 0))
        #expect(LiftraSchemaV2.models.count == 7)
        #expect(LiftraSchemaV3.versionIdentifier == Schema.Version(3, 0, 0))
        #expect(LiftraSchemaV3.models.count == 8)
        #expect(LiftraSchemaV4.versionIdentifier == Schema.Version(4, 0, 0))
        #expect(LiftraSchemaV4.models.count == 8)
        #expect(LiftraSchemaV5.versionIdentifier == Schema.Version(5, 0, 0))
        #expect(LiftraSchemaV5.models.count == 9)
        #expect(LiftraMigrationPlan.schemas.count == 5)
        #expect(LiftraMigrationPlan.stages.count == 4)
        _ = try LiftraModelContainer.make(inMemory: true)
    }

    // 移行計画は最後の版まで進めるため、途中の版の形では開けない。常に今の版で開く。
    @Test func V1のストアを今の版で開くとメニューが残り順番はメニューの並びになる() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Liftra.store")
        let chest = Routine.fixture(name: "胸", sortOrder: 0)
        let back = Routine.fixture(name: "背中", sortOrder: 1)

        do {
            let v1 = Schema(versionedSchema: LiftraSchemaV1.self)
            let container = try ModelContainer(for: v1, configurations: [ModelConfiguration(schema: v1, url: url)])
            let context = ModelContext(container)
            RoutineMapper.insert(chest, into: context)
            RoutineMapper.insert(back, into: context)
            try context.save()
        }

        let migrated = try LiftraModelContainer.make(url: url)
        let repository = SwiftDataRoutineRepository(modelContainer: migrated)

        #expect(try await repository.all().map(\.name) == ["胸", "背中"])
        #expect(try await repository.rotation() == [chest.id, back.id])
    }
}

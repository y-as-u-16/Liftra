import Foundation
import SwiftData
import Testing
@testable import Liftra

struct MuscleTargetTests {
    private static let incline = Exercise(
        id: UUID(), masterKey: "incline", names: ["ja": "インクライン"], aliases: [],
        muscleTargets: [
            MuscleTarget(muscle: .triceps, emphasis: .low),
            MuscleTarget(muscle: .midChest, emphasis: .low),
            MuscleTarget(muscle: .upperChest, emphasis: .high),
            MuscleTarget(muscle: .frontDelts, emphasis: .medium),
        ],
        isCustom: false
    )

    @Test func 効き具合の重みは多め普通少なめの順に小さくなる() {
        #expect(MuscleEmphasis.high.weight == 1.0)
        #expect(MuscleEmphasis.medium.weight == 0.6)
        #expect(MuscleEmphasis.low.weight == 0.3)
    }

    @Test func 主働筋と補助筋で作ると主働筋は多め補助筋は少なめになる() {
        let exercise = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "ベンチ"], aliases: [],
            primaryMuscle: .midChest, secondaryMuscles: [.frontDelts, .triceps], isCustom: true
        )

        #expect(exercise.muscleTargets == [
            MuscleTarget(muscle: .midChest, emphasis: .high),
            MuscleTarget(muscle: .frontDelts, emphasis: .low),
            MuscleTarget(muscle: .triceps, emphasis: .low),
        ])
    }

    @Test func 効き具合の強い順に並べ同じ強さは渡した順を保ち一番強い筋肉を主働筋とする() {
        let exercise = Self.incline

        #expect(exercise.muscleTargets.map(\.muscle) == [.upperChest, .frontDelts, .triceps, .midChest])
        #expect(exercise.primaryMuscle == .upperChest)
        #expect(exercise.secondaryMuscles == [.frontDelts, .triceps, .midChest])
        #expect(exercise.muscleGroup == .chest)
        #expect(exercise.trainedGroups == [.chest, .shoulders, .triceps])
    }

    @Test func 同じ筋肉を重ねて渡すと強い方の効き具合を残す() {
        let exercise = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "テスト"], aliases: [],
            muscleTargets: [MuscleTarget(muscle: .lats, emphasis: .low), MuscleTarget(muscle: .lats, emphasis: .medium)],
            isCustom: true
        )

        #expect(exercise.muscleTargets == [MuscleTarget(muscle: .lats, emphasis: .medium)])
    }

    @Test func 筋肉ごとの重みと部位ごとの重みを出す() {
        let exercise = Self.incline

        #expect(exercise.muscleWeights == [.upperChest: 1.0, .frontDelts: 0.6, .midChest: 0.3, .triceps: 0.3])
        // 胸の上部と中部を両方数えると、1セットが胸1.3セットになってしまう。
        #expect(exercise.groupWeights == [.chest: 1.0, .shoulders: 0.6, .triceps: 0.3])
    }

    @Test func 部位を選ばなかった種目は筋肉マップに数えず部位の集計ではその部位で1セットと数える() {
        let exercise = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "バーピー"], aliases: [],
            muscleGroup: .fullBody, muscleTargets: [], isCustom: true
        )

        #expect(exercise.muscleWeights.isEmpty)
        #expect(exercise.groupWeights == [.fullBody: 1.0])
        #expect(exercise.primaryMuscle == nil)
    }

    @Test func 効き具合は保存して読み直しても変わらない() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [Self.incline])
        )

        let stored = try #require(try await repository.all().first)

        #expect(stored.muscleTargets == Self.incline.muscleTargets)
    }

    @Test func 効き具合を持たない行は主働筋を多め補助筋を少なめとして読む() {
        let legacy = ExerciseModel(exercise: Self.incline, now: Date())
        legacy.muscleGroupRaw = "upperChest"
        legacy.secondaryMusclesRaw = ["frontDelts", "triceps"]
        legacy.muscleTargetsRaw = []

        #expect(legacy.domain.muscleTargets == [
            MuscleTarget(muscle: .upperChest, emphasis: .high),
            MuscleTarget(muscle: .frontDelts, emphasis: .low),
            MuscleTarget(muscle: .triceps, emphasis: .low),
        ])
    }

    @Test func V3で保存したストアを開いても種目と部位が残る() async throws {
        let url = URL.temporaryDirectory.appending(path: "muscle-target-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        try saveExerciseWithSchemaV3(id: id, at: url)

        let container = try LiftraModelContainer.make(url: url)
        let migrated = try #require(try ModelContext(container).fetch(FetchDescriptor<ExerciseModel>()).first)
        #expect(migrated.muscleTargetsRaw == ["upperChest:high", "frontDelts:low"])
        #expect(!migrated.hasCustomMuscles)

        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: []))
        let stored = try #require(try await repository.all().first)

        #expect(stored.id == id)
        #expect(stored.muscleTargets == [
            MuscleTarget(muscle: .upperChest, emphasis: .high),
            MuscleTarget(muscle: .frontDelts, emphasis: .low),
        ])
    }

    @Test func 同梱のインクラインは胸の上部が多めで中部が少なめ() throws {
        let catalog = try BundledExerciseCatalog().load()
        let incline = try #require(catalog.first { $0.masterKey == "incline_dumbbell_press" })

        #expect(incline.muscleWeights[.upperChest] == 1.0)
        #expect(incline.muscleWeights[.midChest] == 0.3)
    }

    @Test func 筋肉ごとのセット数は効き具合の重みを掛けて足す() {
        let workout = Workout.fixture(plan: [(Self.incline, [(30, 10), (30, 10), (30, 10)])], finished: true)

        let sets = TrainingSummary.setsByMuscle(workouts: [workout]) { $0 == Self.incline.id ? Self.incline.muscleWeights : [:] }

        #expect(sets[.upperChest] == 3.0)
        #expect(abs((sets[.midChest] ?? 0) - 0.9) < 1e-9)
        #expect(abs((sets[.frontDelts] ?? 0) - 1.8) < 1e-9)
    }

    @Test func 部位ごとのセット数も重みを掛けて足す() {
        let workout = Workout.fixture(plan: [(Self.incline, [(30, 10), (30, 10)])], finished: true)

        let summary = TrainingSummary.make(workouts: [workout]) { $0 == Self.incline.id ? Self.incline.groupWeights : nil }

        #expect(summary.setsByMuscleGroup[.chest] == 2.0)
        #expect(abs((summary.setsByMuscleGroup[.shoulders] ?? 0) - 1.2) < 1e-9)
        #expect(abs((summary.setsByMuscleGroup[.triceps] ?? 0) - 0.6) < 1e-9)
    }

    @Test func インクラインを1回やるとホームで胸の上部が中部より濃くなる() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek),
            builtIns: StubBuiltInExerciseSource(exercises: [Self.incline]),
            languageCode: "ja"
        )
        let incline = try #require(try await dependencies.getExercises.all().first)
        for _ in 0..<3 {
            _ = try await dependencies.logSet.execute(exerciseID: incline.id, input: .fixture())
        }
        _ = try await dependencies.finishWorkout.execute()

        let summary = try await dependencies.getMuscleMap.execute()

        let upper = try #require(summary.setsPerWeek[.upperChest])
        let middle = try #require(summary.setsPerWeek[.midChest])
        #expect(upper > middle)
        #expect(abs(middle / upper - 0.3) < 1e-9)
    }

    private func saveExerciseWithSchemaV3(id: UUID, at url: URL) throws {
        let schema = Schema(versionedSchema: LiftraSchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let context = ModelContext(container)
        let model = LiftraSchemaV1.ExerciseModel()
        model.id = id
        model.names = ["ja": "インクライン"]
        model.muscleGroupRaw = "upperChest"
        model.secondaryMusclesRaw = ["frontDelts"]
        model.isCustom = true
        context.insert(model)
        try context.save()
    }
}

struct MuscleTargetGroupTests {
    @Test func 効き具合の選択欄に全部の筋肉が1度ずつ出る() {
        let listed = MuscleTargetGroup.all.flatMap(\.muscles)

        #expect(listed.count == Muscle.allCases.count)
        #expect(Set(listed) == Set(Muscle.allCases))
    }
}

struct MuscleTargetCyclingTests {
    @Test func 図で筋肉をタップするたびに多め普通少なめ使わないの順に変わる() {
        var targets: [MuscleTarget] = []
        var seen: [MuscleEmphasis?] = []
        for _ in 0..<4 {
            targets = MuscleTarget.cycling(.upperChest, in: targets)
            seen.append(targets.first { $0.muscle == .upperChest }?.emphasis)
        }

        #expect(seen == [.high, .medium, .low, nil])
        #expect(targets.isEmpty)
    }

    @Test func タップした筋肉だけを変え強い順の並びを保つ() {
        let targets = [MuscleTarget(muscle: .upperChest, emphasis: .high), MuscleTarget(muscle: .triceps, emphasis: .low)]

        let cycled = MuscleTarget.cycling(.frontDelts, in: targets)

        #expect(cycled == [
            MuscleTarget(muscle: .upperChest, emphasis: .high),
            MuscleTarget(muscle: .frontDelts, emphasis: .high),
            MuscleTarget(muscle: .triceps, emphasis: .low),
        ])
    }

    @Test func 同じ部位の筋肉が複数あっても部位の重みは一番強いものにする() {
        let exercise = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "フライ"], aliases: [],
            muscleTargets: [MuscleTarget(muscle: .upperChest, emphasis: .low), MuscleTarget(muscle: .midChest, emphasis: .medium)],
            isCustom: true
        )

        #expect(exercise.groupWeights == [.chest: MuscleEmphasis.medium.weight])
    }

    @Test(arguments: ["upperChest", "foo:high", "upperChest:huge", "upperChest:high:x", ""])
    func 壊れた保存値は読まない(raw: String) {
        #expect(MuscleTargetCoding.decode(raw) == nil)
    }
}

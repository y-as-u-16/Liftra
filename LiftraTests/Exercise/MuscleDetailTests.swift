import Foundation
import Testing
@testable import Liftra

struct MuscleDetailTests {
    @Test(arguments: [
        ("chest", Muscle.midChest),
        ("back", .lats),
        ("shoulders", .sideDelts),
        ("core", .abs),
        ("biceps", .biceps),
        ("upperChest", .upperChest),
    ])
    func 細かく分ける前の部位名も代表の筋肉として読む(stored: String, expected: Muscle) {
        #expect(Muscle(storedValue: stored) == expected)
    }

    @Test(arguments: ["fullBody", "other", "unknown"])
    func 全身やその他は筋肉に当てない(stored: String) {
        #expect(Muscle(storedValue: stored) == nil)
    }

    @Test func どの筋肉もいずれかの部位に属しその部位の筋肉一覧に入る() {
        for muscle in Muscle.allCases {
            #expect(muscle.group.muscles.contains(muscle))
        }
    }

    @Test func 主働筋を省くと部位の代表で数え補助筋から主働筋を除く() {
        let exercise = Exercise.fixture(muscleGroup: .chest)
        let withSecondary = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "テスト"], aliases: [],
            primaryMuscle: .upperChest, secondaryMuscles: [.upperChest, .frontDelts], isCustom: true
        )

        #expect(exercise.primaryMuscle == .midChest)
        #expect(withSecondary.muscleGroup == .chest)
        #expect(withSecondary.secondaryMuscles == [.frontDelts])
        #expect(withSecondary.trainedGroups == [.chest, .shoulders])
    }

    @Test func 細かい部位は保存して読み直しても変わらない() async throws {
        let incline = Exercise(
            id: UUID(), masterKey: "incline", names: ["ja": "インクライン"], aliases: [],
            muscleGroup: .chest, primaryMuscle: .upperChest, secondaryMuscles: [.frontDelts, .triceps], isCustom: false
        )
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [incline])
        )

        let stored = try #require(try await repository.all().first)

        #expect(stored.primaryMuscle == .upperChest)
        #expect(stored.secondaryMuscles == [.frontDelts, .triceps])
    }

    @Test func 投入済みの標準種目は同梱データの部位に合わせて更新する() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let old = Exercise.fixture(masterKey: "barbell_deadlift", ja: "デッドリフト", muscleGroup: .back)
        _ = try await SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: [old])).all()
        let updated = Exercise(
            id: UUID(), masterKey: "barbell_deadlift", names: ["ja": "デッドリフト"], aliases: [],
            primaryMuscle: .lowerBack, secondaryMuscles: [.glutes, .hamstrings], isCustom: false
        )

        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: [updated]))
        let stored = try #require(try await relaunched.all().first)

        #expect(stored.primaryMuscle == .lowerBack)
        #expect(stored.secondaryMuscles == [.glutes, .hamstrings])
    }

    @Test func 同梱の種目データは読めて全部の筋肉に主働筋の種目がある() throws {
        let catalog = try BundledExerciseCatalog().load()

        #expect(Set(catalog.compactMap(\.primaryMuscle)) == Set(Muscle.allCases))
        #expect(catalog.allSatisfy { $0.primaryMuscle?.group == $0.muscleGroup })
        #expect(Set(catalog.compactMap(\.masterKey)).count == catalog.count)
    }
}

struct RotationAndRestTests {
    private func makeDependencies(goals: InMemoryTrainingGoalRepository = InMemoryTrainingGoalRepository()) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: goals,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
    }

    @Test func 回さない設定にすると次のメニューを出さず戻すと出す() async throws {
        let dependencies = try makeDependencies()
        let catalog = try await dependencies.getExercises.all()
        _ = try await dependencies.applySplitTemplate.execute(SplitTemplate.all[0].routines(using: catalog))
        #expect(try await dependencies.getSplit.execute().next != nil)

        await dependencies.setRotationEnabled.execute(false)
        let disabled = try await dependencies.getSplit.execute()

        #expect(!disabled.isRotationEnabled)
        #expect(disabled.next == nil)
        #expect(!disabled.routines.isEmpty)

        await dependencies.setRotationEnabled.execute(true)
        #expect(try await dependencies.getSplit.execute().next != nil)
    }

    @Test func 回すかどうかは端末に保存され作り直しても読める() async {
        let suiteName = "RotationAndRestTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isRotationEnabled() == nil)
        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveRotationEnabled(false)

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).isRotationEnabled() == false)
    }

    @Test func 休憩時間を変えると今回の種目と次回の既定の両方に効く() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.startWorkout.execute()
        let bench = try #require(try await dependencies.getExercises.all().first { $0.masterKey == Exercise.benchPress.masterKey })
        let started = try await dependencies.addExerciseToWorkout.execute(exerciseID: bench.id)
        let workoutExercise = try #require(started.exercises.first)

        let updated = try await dependencies.setRestDuration.execute(workoutExerciseID: workoutExercise.id, seconds: 90)

        #expect(updated.exercises.first?.restSeconds == 90)
        #expect(try await dependencies.getExercises.find(ids: [bench.id]).first?.defaultRestSeconds == 90)
    }

    @Test(arguments: [0, RestTimer.maxSeconds + 1])
    func 範囲外の休憩時間は受け付けない(seconds: Int) async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.startWorkout.execute()
        let bench = try #require(try await dependencies.getExercises.all().first)
        let started = try await dependencies.addExerciseToWorkout.execute(exerciseID: bench.id)
        let workoutExercise = try #require(started.exercises.first)

        await #expect(throws: WorkoutError.invalidRestSeconds) {
            try await dependencies.setRestDuration.execute(workoutExerciseID: workoutExercise.id, seconds: seconds)
        }
        #expect(try await dependencies.getExercises.find(ids: [bench.id]).first?.defaultRestSeconds != seconds)
    }
}

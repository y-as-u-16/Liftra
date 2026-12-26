import Foundation
import SwiftData
import Testing
@testable import Liftra

/// アップデートで足した種目と、同じ名前の自作の種目を1つにまとめる（Issue #148）。
/// 参照の書き換えを保存し直して確かめるため、ファイルのストアを開き直して読む。
final class DuplicateExerciseMergerTests {
    private struct SaveInterrupted: Error {}

    private let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var url: URL { directory.appending(path: "Liftra.store") }
    private let bundled = Exercise(
        id: UUID(), masterKey: "incline_bench_press",
        names: ["ja": "インクラインベンチプレス", "en": "Incline Bench Press"], aliases: ["インクラインバーベル"],
        muscleTargets: [MuscleTarget(muscle: .upperChest, emphasis: .high)],
        equipment: .barbell, defaultRestSeconds: 180, isCustom: false
    )

    init() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func custom(_ name: String = "インクラインベンチプレス", muscleGroup: MuscleGroup = .other, rest: Int? = nil) -> Exercise {
        .fixture(ja: name, muscleGroup: muscleGroup, defaultRestSeconds: rest, isCustom: true)
    }

    private func insert(_ exercises: [Exercise], workouts: [Workout] = [], routines: [Routine] = [], notes: [(UUID, String)] = []) throws {
        let context = ModelContext(try LiftraModelContainer.make(url: url))
        for (index, exercise) in exercises.enumerated() {
            context.insert(ExerciseModel(exercise: exercise, now: Date(timeIntervalSince1970: Double(index))))
        }
        for workout in workouts {
            let model = WorkoutModel(id: workout.id)
            context.insert(model)
            WorkoutMapper.apply(workout, to: model, in: context, now: workout.startedAt)
        }
        for routine in routines { RoutineMapper.insert(routine, into: context) }
        for (index, note) in notes.enumerated() {
            context.insert(ExerciseNoteModel(exerciseID: note.0, text: note.1, updatedAt: Date(timeIntervalSince1970: Double(index))))
        }
        try context.save()
    }

    private func merge(willSave: ([UUID: UUID]) throws -> Void = { _ in }) throws {
        try DuplicateExerciseMerger(container: LiftraModelContainer.make(url: url)).run(catalog: { [bundled] }, willSave: willSave)
    }

    private func reopened() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(url: url),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [bundled]),
            languageCode: "ja"
        )
    }

    // MARK: 同梱の種目がまだ入っていないとき

    @Test func 自作の種目がIDを変えずに同梱の種目になり一覧に1つだけ出る() async throws {
        let mine = custom()
        try insert([mine])

        try merge()

        let all = try await reopened().getExercises.all()
        #expect(all.map(\.id) == [mine.id])
        let adopted = try #require(all.first)
        #expect(adopted.masterKey == bundled.masterKey)
        #expect(adopted.isCustom == false)
        #expect(adopted.names == bundled.names)
        #expect(adopted.aliases == bundled.aliases)
        #expect(adopted.muscleTargets == bundled.muscleTargets)
        #expect(adopted.defaultRestSeconds == 180)
        #expect(adopted.equipment == .barbell)
    }

    @Test func 利用者が決めた部位と記録方式と休憩時間とメモは残る() async throws {
        let mine = custom(muscleGroup: .shoulders, rest: 75).with(trackingType: .repsOnly)
        try insert([mine], notes: [(mine.id, "ベンチは30度")])

        try merge()

        let adopted = try #require(try await reopened().getExercises.all().first)
        #expect(adopted.muscleTargets == mine.muscleTargets)
        #expect(adopted.trackingType == .repsOnly)
        #expect(adopted.defaultRestSeconds == 75)
        #expect(adopted.note == "ベンチは30度")
    }

    @Test func 自重の種目と重なっても記録した重量の意味は変わらない() async throws {
        let mine = custom("懸垂")
        let pullUp = Exercise.fixture(masterKey: "pull_up", ja: "懸垂", equipment: .bodyweight)
        try insert([mine])

        try DuplicateExerciseMerger(container: LiftraModelContainer.make(url: url)).run(catalog: { [pullUp] })

        let adopted = try #require(try await reopened().getExercises.all().first { $0.id == mine.id })
        #expect(adopted.masterKey == "pull_up")
        #expect(adopted.weightMeaning == mine.weightMeaning)
    }

    @Test(arguments: ["ｲﾝｸﾗｲﾝﾍﾞﾝﾁﾌﾟﾚｽ", "インクライン ベンチ・プレス", "いんくらいんべんちぷれす", "incline bench press"])
    func 表記の揺れは同じ名前とみなす(name: String) async throws {
        let mine = custom(name)
        try insert([mine])

        try merge()

        #expect(try await reopened().getExercises.all().map(\.id) == [mine.id])
    }

    @Test(arguments: ["インクラインバーベル", "インクラインベンチ", "マイインクラインベンチプレス"])
    func 別名や一部だけが同じ種目はまとめない(name: String) async throws {
        let mine = custom(name)
        try insert([mine])

        try merge()

        let all = try await reopened().getExercises.all()
        #expect(all.count == 2)
        #expect(all.first { $0.id == mine.id } == mine)
    }

    @Test func 削除した自作の種目と重なっても記録とのつながりを残し一覧には戻さない() async throws {
        let mine = custom()
        try insert([mine], workouts: [.fixture(plan: [(mine, [(60, 8)])], finished: true)])
        let container = try LiftraModelContainer.make(url: url)
        #expect(try await SwiftDataExerciseRepository(modelContainer: container, builtIns: StubBuiltInExerciseSource(exercises: [])).setArchived(true, id: mine.id))

        try merge()

        let dependencies = try reopened()
        #expect(try await dependencies.getExercises.all().isEmpty)
        #expect(try await dependencies.getExercises.archived().map(\.id) == [mine.id])
        #expect(try await dependencies.getPreviousRecord.execute(exerciseID: mine.id)?.sets.count == 1)
    }

    // MARK: すでに2つに分かれているとき

    @Test func 両方の記録とルーティンとメモが1つの種目につながる() async throws {
        let mine = custom()
        let old = Workout.fixture(startedAt: Date(timeIntervalSince1970: 1_000), plan: [(mine, [(50, 8), (50, 7)])], finished: true)
        let recent = Workout.fixture(startedAt: Date(timeIntervalSince1970: 90_000), plan: [(bundled, [(60, 5)])], finished: true)
        let routine = Routine.fixture(exercises: [(bundled, 4)])
        try insert([mine, bundled], workouts: [old, recent], routines: [routine], notes: [(mine.id, "30度"), (bundled.id, "肩に注意")])

        var replaced: [UUID: UUID] = [:]
        try merge { replaced = $0 }

        #expect(replaced == [bundled.id: mine.id])
        let dependencies = try reopened()
        let all = try await dependencies.getExercises.all()
        #expect(all.map(\.id) == [mine.id])
        #expect(all.first?.note == "30度\n肩に注意")
        let workouts = try await dependencies.getRecentWorkouts.execute(limit: 10)
        #expect(workouts.flatMap(\.exercises).map(\.exerciseID) == [mine.id, mine.id])
        #expect(workouts.map(\.completedSetCount) == [1, 2])
        #expect(try await dependencies.getPreviousRecord.execute(exerciseID: mine.id)?.sets.map(\.weightKg) == [60])
        #expect(PersonalRecords.make(from: workouts)[mine.id]?.maxWeightKg == 60)
        #expect(try await dependencies.getRoutines.execute().first?.exercises.map(\.exerciseID) == [mine.id])
    }

    @Test func 同じトレーニングとルーティンに両方あれば1つにまとめセットを失わない() async throws {
        let mine = custom()
        var workout = Workout.fixture(plan: [(mine, [(50, 8), (50, 7)]), (.squat, [(80, 5)]), (bundled, [(60, 5)])])
        let activeID = try #require(workout.orderedExercises.last?.id)
        workout.activeExerciseID = activeID
        workout.rest = RestTimer(workoutExerciseID: activeID, startedAt: Date(timeIntervalSince1970: 2_000), endsAt: Date(timeIntervalSince1970: 2_090))
        workout.exercises[0].note = "軽め"
        workout.exercises[2].note = "重め"
        let setIDs = workout.exercises.flatMap(\.sets).map(\.id)
        var routine = Routine.fixture(exercises: [(mine, 12), (.squat, 3), (bundled, 11)])
        routine.exercises[2].targetWeightKg = 60
        routine.exercises[0].targetReps = nil
        routine.exercises[2].targetReps = 5
        routine.exercises[2].restSeconds = 120
        try insert([mine, .squat, bundled], workouts: [workout], routines: [routine])

        try merge()

        let dependencies = try reopened()
        let stored = try #require(try await dependencies.getActiveWorkout.execute())
        #expect(stored.orderedExercises.map(\.exerciseID) == [mine.id, Exercise.squat.id])
        let merged = try #require(stored.orderedExercises.first)
        #expect(merged.sets.map(\.weightKg) == [50, 50, 60])
        #expect(merged.sets.map(\.sortOrder) == [0, 1, 2])
        #expect(merged.note == "軽め\n重め")
        #expect(stored.activeExerciseID == merged.id)
        #expect(stored.rest?.workoutExerciseID == merged.id)
        #expect(Set(stored.exercises.flatMap(\.sets).map(\.id)) == Set(setIDs))
        let saved = try #require(try await dependencies.getRoutines.execute().first)
        #expect(saved.exercises.map(\.exerciseID) == [mine.id, Exercise.squat.id])
        #expect(saved.exercises.map(\.setCount) == [20, 3])
        #expect(saved.exercises[0].targetWeightKg == 60)
        #expect(saved.exercises[0].targetReps == 5)
        #expect(saved.exercises[0].restSeconds == 120)
    }

    @Test func どちらかが表示中なら一覧に残る() async throws {
        let mine = custom()
        try insert([mine, bundled])
        let repository = SwiftDataExerciseRepository(modelContainer: try LiftraModelContainer.make(url: url), builtIns: StubBuiltInExerciseSource(exercises: []))
        #expect(try await repository.setArchived(true, id: mine.id))

        try merge()

        #expect(try await reopened().getExercises.all().map(\.id) == [mine.id])
    }

    @Test func 同梱の種目で変えた設定は自作で決めていなければ残る() async throws {
        let mine = custom()
        try insert([mine, bundled])
        let repository = SwiftDataExerciseRepository(modelContainer: try LiftraModelContainer.make(url: url), builtIns: StubBuiltInExerciseSource(exercises: []))
        #expect(try await repository.setMuscleTargets([MuscleTarget(muscle: .triceps, emphasis: .high)], id: bundled.id))
        #expect(try await repository.setDefaultRestSeconds(45, id: bundled.id))
        #expect(try await repository.setTrackingType(.repsOnly, id: bundled.id))

        try merge()

        let all = try await reopened().getExercises.all()
        #expect(all.first?.primaryMuscle == .triceps)
        #expect(all.first?.defaultRestSeconds == 45)
        #expect(all.first?.trackingType == .repsOnly)
    }

    @Test func 上限を超えてつないだメモは開いて保存し直しても欠けない() async throws {
        let mine = custom()
        let (first, second) = (String(repeating: "あ", count: 150), String(repeating: "い", count: 150))
        try insert([mine, bundled], notes: [(mine.id, first), (bundled.id, second)])

        try merge()

        let dependencies = try reopened()
        let note = try #require(try await dependencies.getExercises.all().first?.note)
        #expect(note == first + "\n" + second)
        #expect(try await dependencies.setExerciseNote.execute(note, exerciseID: mine.id) == note)
    }

    @Test func 同名の自作が2つあれば表示中の方を残し記録は両方つなぐ() async throws {
        let (deleted, shown) = (custom(), custom("ｲﾝｸﾗｲﾝﾍﾞﾝﾁﾌﾟﾚｽ"))
        try insert([deleted, shown], workouts: [.fixture(plan: [(deleted, [(50, 8)])], finished: true)])
        let repository = SwiftDataExerciseRepository(modelContainer: try LiftraModelContainer.make(url: url), builtIns: StubBuiltInExerciseSource(exercises: []))
        #expect(try await repository.setArchived(true, id: deleted.id))

        try merge()

        let dependencies = try reopened()
        #expect(try await dependencies.getExercises.all().map(\.id) == [shown.id])
        #expect(try await dependencies.getExercises.archived().isEmpty)
        #expect(try await dependencies.getPreviousRecord.execute(exerciseID: shown.id)?.sets.map(\.weightKg) == [50])
    }

    // MARK: 繰り返しと失敗

    @Test func 何度起動しても結果が変わらない() async throws {
        let mine = custom()
        try insert([mine, bundled], workouts: [.fixture(plan: [(mine, [(50, 8)]), (bundled, [(60, 5)])], finished: true)])
        try merge()
        let first = try await reopened().getRecentWorkouts.execute(limit: 10)
        let firstExercises = try await reopened().getExercises.all()

        var savedAgain = false
        try merge { _ in savedAgain = true }

        #expect(savedAgain == false)
        #expect(try await reopened().getRecentWorkouts.execute(limit: 10) == first)
        #expect(try await reopened().getExercises.all() == firstExercises)
    }

    @Test func 途中で失敗したら何も変わらず次の起動でまとめ直せる() async throws {
        let mine = custom()
        let workout = Workout.fixture(plan: [(mine, [(50, 8)]), (bundled, [(60, 5)])], finished: true)
        try insert([mine, bundled], workouts: [workout])

        #expect(throws: SaveInterrupted.self) { try merge { _ in throw SaveInterrupted() } }

        #expect(try await reopened().getExercises.all().count == 2)
        let untouched = try await reopened().getRecentWorkouts.execute(limit: 10)
        #expect(untouched.flatMap(\.orderedExercises).map(\.exerciseID) == [mine.id, bundled.id])

        try merge()

        let merged = try await reopened().getRecentWorkouts.execute(limit: 10)
        #expect(merged.flatMap(\.exercises).map(\.exerciseID) == [mine.id])
        #expect(merged.map(\.completedSetCount) == [2])
    }

    // MARK: ピン留め

    @Test func ピン留めは残す種目に付け替え重なりは1つにする() async throws {
        let suite = "DuplicateExerciseMergerTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let goals = UserDefaultsTrainingGoalRepository(suiteName: suite)
        let (kept, removed, other) = (UUID(), UUID(), UUID())
        await goals.savePinnedExerciseIDs([removed, other, kept])

        goals.replacePinnedExerciseIDs([removed: kept])

        #expect(await goals.pinnedExerciseIDs() == [kept, other])
    }
}

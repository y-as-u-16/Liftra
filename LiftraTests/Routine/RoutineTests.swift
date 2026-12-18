import Foundation
import SwiftData
import Testing
@testable import Liftra

struct RoutineTests {
    private let chest = Routine.fixture(name: "胸", sortOrder: 0)
    private let back = Routine.fixture(name: "背中", muscles: [.back], sortOrder: 1)
    private let legs = Routine.fixture(name: "脚", muscles: [.quadriceps], exercises: [(.squat, 4)], sortOrder: 2)

    @Test func 次の日は直前に行った日の次で最後の次は最初に戻る() {
        let rotation = [chest.id, back.id, legs.id]

        #expect(SplitRotation.nextIndex(in: rotation, history: [chest.id]) == 1)
        #expect(SplitRotation.nextIndex(in: rotation, history: [legs.id]) == 0)
        #expect(SplitRotation.nextIndex(in: rotation, history: []) == 0)
        #expect(SplitRotation.nextIndex(in: rotation, history: [UUID()]) == 0)
        #expect(SplitRotation.nextIndex(in: [], history: [chest.id]) == nil)
    }

    @Test func 同じメニューが何度も出る順番でも記録の並びから位置を決める() {
        let upperA = UUID(), lower = UUID(), upperB = UUID()
        let rotation = [upperA, lower, upperB, lower]

        // 新しい順。上半身A → 下半身 と来たら次は上半身B。
        #expect(SplitRotation.nextIndex(in: rotation, history: [lower, upperA]) == 2)
        #expect(SplitRotation.nextIndex(in: rotation, history: [lower, upperB]) == 0)
        #expect(SplitRotation.nextIndex(in: rotation, history: [upperB, lower, upperA]) == 3)
        // 下半身だけでは決まらないので、順番の前のほうを選ぶ。
        #expect(SplitRotation.nextIndex(in: rotation, history: [lower]) == 2)
        // 順番に無い記録（自由なトレーニングや消したメニュー）は飛ばす。
        #expect(SplitRotation.nextIndex(in: rotation, history: [UUID(), lower, UUID(), upperB]) == 0)
    }

    @Test func 回す順番を変えたあとは新しい順番で次の日を決める() async throws {
        let upperA = Routine.fixture(name: "上半身A", sortOrder: 0)
        let lower = Routine.fixture(name: "下半身", sortOrder: 1)
        let upperB = Routine.fixture(name: "上半身B", sortOrder: 2)
        let routines = InMemoryRoutineRepository(routines: [upperA, lower, upperB])
        var first = Workout.fixture(startedAt: FixedClock.date, finished: true)
        first.routineID = upperA.id
        var second = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(86_400), finished: true)
        second.routineID = lower.id
        let workouts = InMemoryWorkoutRepository(workouts: [first, second])

        try await SaveRotationUseCase(routines: routines).execute([upperA.id, lower.id, upperB.id, lower.id, UUID()])
        let split = try await GetSplitUseCase(routines: routines, workouts: workouts).execute()

        #expect(split.rotation.map(\.name) == ["上半身A", "下半身", "上半身B", "下半身"])
        #expect(split.nextIndex == 2)
        #expect(split.next == upperB)
        #expect(split.routines.count == 3)
    }

    @Test func 順番を決めていなければメニューの並びで回し消したメニューは順番から外れる() async throws {
        let routines = InMemoryRoutineRepository(routines: [chest, back, legs])
        let workouts = InMemoryWorkoutRepository(workouts: [])

        let initial = try await GetSplitUseCase(routines: routines, workouts: workouts).execute()
        #expect(initial.rotation == [chest, back, legs])
        #expect(initial.next == chest)

        try await SaveRotationUseCase(routines: routines).execute([chest.id, back.id, chest.id, legs.id])
        try await DeleteRoutineUseCase(routines: routines).execute(id: chest.id)
        let afterDelete = try await GetSplitUseCase(routines: routines, workouts: workouts).execute()

        #expect(afterDelete.rotation.map(\.id) == [back.id, legs.id])
    }

    @Test func 順番の枠が残らなくなればメニューの並びで回す() async throws {
        // 消したメニューしか指していない枠と、順番に入れたメニューを消して枠が空になった場合。
        let orphaned = InMemoryRoutineRepository(routines: [chest, back], rotation: [UUID()])
        let emptied = InMemoryRoutineRepository(routines: [chest, back, legs], rotation: [legs.id, legs.id])
        try await DeleteRoutineUseCase(routines: emptied).execute(id: legs.id)
        let workouts = InMemoryWorkoutRepository(workouts: [])

        let fromOrphaned = try await GetSplitUseCase(routines: orphaned, workouts: workouts).execute()
        let fromEmptied = try await GetSplitUseCase(routines: emptied, workouts: workouts).execute()

        #expect(fromOrphaned.rotation == [chest, back])
        #expect(fromOrphaned.next == chest)
        #expect(fromEmptied.rotation == [chest, back])
    }

    @Test func 範囲外の位置では次のメニューを返さない() {
        #expect(Split(routines: [chest], rotation: [chest], isRotationEnabled: true, nextIndex: 3).next == nil)
        #expect(Split(routines: [chest], rotation: [chest], isRotationEnabled: false, nextIndex: 0).next == nil)
    }

    @Test func メニューが無ければ分割法は空になる() async throws {
        let split = try await GetSplitUseCase(
            routines: InMemoryRoutineRepository(),
            workouts: InMemoryWorkoutRepository(workouts: [])
        ).execute()

        #expect(split == .empty)
        #expect(split.next == nil)
    }

    @Test func 保存前に名前の空白を除き種目の並び順を振り直す() throws {
        var routine = Routine.fixture(name: "  胸の日 ", exercises: [(.benchPress, 3), (.squat, 2)])
        routine.exercises.reverse()

        let validated = try routine.validated()

        #expect(validated.name == "胸の日")
        #expect(validated.exercises.map(\.sortOrder) == [0, 1])
        #expect(validated.exercises.first?.exerciseID == Exercise.squat.id)
    }

    @Test func 名前が空や長すぎるルーティンとセット数が範囲外の種目は保存しない() {
        #expect(throws: RoutineError.emptyName) { try Routine.fixture(name: "  ").validated() }
        #expect(throws: RoutineError.nameTooLong) {
            try Routine.fixture(name: String(repeating: "あ", count: Routine.maxNameLength + 1)).validated()
        }
        #expect(throws: RoutineError.invalidSetCount) { try Routine.fixture(exercises: [(.benchPress, 0)]).validated() }
        #expect(throws: RoutineError.invalidSetCount) { try Routine.fixture(exercises: [(.benchPress, 21)]).validated() }
    }

    @Test func 目標回数と休憩時間は空か範囲内のときだけ保存する() throws {
        var routine = Routine.fixture()
        routine.exercises[0].targetReps = nil
        routine.exercises[0].restSeconds = nil
        #expect(throws: Never.self) { try routine.validated() }

        routine.exercises[0].targetReps = 12
        routine.exercises[0].restSeconds = 90
        let validated = try routine.validated()
        #expect(validated.exercises[0].targetReps == 12)
        #expect(validated.exercises[0].restSeconds == 90)

        routine.exercises[0].targetReps = Routine.targetRepsRange.upperBound + 1
        #expect(throws: RoutineError.invalidTargetReps) { try routine.validated() }
        routine.exercises[0].targetReps = 0
        #expect(throws: RoutineError.invalidTargetReps) { try routine.validated() }

        routine.exercises[0].targetReps = 10
        routine.exercises[0].restSeconds = 0
        #expect(throws: RoutineError.invalidRestSeconds) { try routine.validated() }
    }

    @Test func ホームの次の日はルーティン無しや削除済みの日を飛ばして決める() async throws {
        let routines = InMemoryRoutineRepository(routines: [chest, back, legs])
        var withChest = Workout.fixture(startedAt: FixedClock.date, finished: true)
        withChest.routineID = chest.id
        var withDeleted = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(86_400), finished: true)
        withDeleted.routineID = UUID()
        let free = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(2 * 86_400), finished: true)
        let workouts = InMemoryWorkoutRepository(workouts: [withChest, withDeleted, free])

        let next = try await GetSplitUseCase(routines: routines, workouts: workouts).execute().next

        #expect(next == back)
    }

    @Test func 次のメニューの前回はそのメニューを最後に行った日にする() async throws {
        let routines = InMemoryRoutineRepository(routines: [chest, back, legs])
        var olderChest = Workout.fixture(startedAt: FixedClock.date, finished: true)
        olderChest.routineID = chest.id
        var latestChest = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(86_400), finished: true)
        latestChest.routineID = chest.id
        var latestBack = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(2 * 86_400), finished: true)
        latestBack.routineID = back.id
        let workouts = InMemoryWorkoutRepository(workouts: [olderChest, latestChest, latestBack])

        let split = try await GetSplitUseCase(routines: routines, workouts: workouts).execute()

        #expect(split.lastPerformed(chest) == latestChest.startedAt)
        #expect(split.lastPerformed(back) == latestBack.startedAt)
        #expect(split.lastPerformed(legs) == nil)
        #expect(split.isNeverPerformed(legs))
        #expect(!split.isNeverPerformed(chest))
    }

    @Test func 読み込んだ記録より前に行ったかもしれないメニューは未実施と言い切らない() async throws {
        let routines = InMemoryRoutineRepository(routines: [chest, legs])
        let recent = (0..<GetSplitUseCase.lookback).map { day in
            var workout = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(Double(day) * 86_400), finished: true)
            workout.routineID = chest.id
            return workout
        }
        let workouts = InMemoryWorkoutRepository(workouts: recent)

        let split = try await GetSplitUseCase(routines: routines, workouts: workouts).execute()

        #expect(split.lastPerformed(legs) == nil)
        #expect(!split.isNeverPerformed(legs))
    }

    @Test func ひな形から作ると今のルーティンを置き換え並び順を振る() async throws {
        let repository = InMemoryRoutineRepository(routines: [chest])
        let catalog = try BundledExerciseCatalog().load()
        let template = SplitTemplate.pushPullLegs.routines(using: catalog)

        let applied = try await ApplySplitTemplateUseCase(routines: repository).execute(template)

        #expect(applied.count == 3)
        #expect(await repository.all().map(\.sortOrder) == [0, 1, 2])
        #expect(await repository.find(id: chest.id) == nil)
    }

    @Test func 初心者向けの全身のひな形を最初に出す() {
        #expect(SplitTemplate.all.first?.id == SplitTemplate.fullBody.id)
        #expect(SplitTemplate.fullBody.days.count == 2)
    }

    @Test(arguments: SplitTemplate.all.map(\.id))
    func ひな形の種目はすべて同梱の種目マスタにある(templateID: String) throws {
        let catalog = try BundledExerciseCatalog().load()
        let template = try #require(SplitTemplate.all.first { $0.id == templateID })

        let routines = template.routines(using: catalog)

        #expect(routines.count == template.days.count)
        for (routine, day) in zip(routines, template.days) {
            #expect(routine.exercises.count == day.exercises.count)
            #expect(!routine.targetMuscles.isEmpty)
        }
    }
}

struct WorkoutFromRoutineTests {
    private let clock = SteppingClock()

    @Test func ルーティンから始めると予定のセットが前回の値で並ぶ() async throws {
        let previous = Workout.fixture(plan: [(.benchPress, [(75, 8), (77.5, 6)])], finished: true)
        let routine = Routine.fixture(exercises: [(.benchPress, 3), (.squat, 2)])
        let workouts = InMemoryWorkoutRepository(workouts: [previous])
        let useCase = StartWorkoutFromRoutineUseCase(
            workouts: workouts,
            routines: InMemoryRoutineRepository(routines: [routine]),
            exercises: InMemoryExerciseRepository(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            now: clock.now
        )

        let started = try await useCase.execute(routineID: routine.id)

        #expect(started.name == "胸の日")
        #expect(started.routineID == routine.id)
        #expect(started.completedSetCount == 0)
        let bench = started.exercises[0]
        // 前回の1・2セット目、3セット目は前回の最後の値を入れる。
        #expect(bench.sets.map(\.weightKg) == [75, 77.5, 77.5])
        // 前回記録の無い種目はルーティンの目標回数を入れる。
        #expect(started.exercises[1].sets.map(\.reps) == [8, 8])
        #expect(started.activeExerciseID == bench.id)
    }

    @Test func 実施中があるとルーティンから始められない() async throws {
        let routine = Routine.fixture()
        let useCase = StartWorkoutFromRoutineUseCase(
            workouts: InMemoryWorkoutRepository(workouts: [.fixture()]),
            routines: InMemoryRoutineRepository(routines: [routine]),
            exercises: InMemoryExerciseRepository(exercises: [.benchPress]),
            languageCode: "ja",
            now: clock.now
        )

        await #expect(throws: WorkoutError.workoutAlreadyInProgress) {
            try await useCase.execute(routineID: routine.id)
        }
    }

    @Test func Siriで記録するとその種目の最初の予定のセットを埋める() throws {
        let routine = Routine.fixture(exercises: [(.benchPress, 3)])
        let started = Workout.start(
            routine: routine,
            exercises: [.benchPress],
            previousRecords: [:],
            languageCode: "ja",
            at: FixedClock.date
        )

        let (updated, logged) = try started.loggingSet(
            .fixture(weightKg: 80, reps: 5, source: .siri),
            for: .benchPress,
            languageCode: "ja",
            at: FixedClock.date.addingTimeInterval(60)
        )

        let bench = updated.exercises[0]
        #expect(bench.sets.count == 3)
        #expect(logged.set.id == started.exercises[0].sets[0].id)
        #expect(bench.sets[0].weightKg == 80)
        #expect(bench.completedSets.count == 1)
    }
}

struct WorkoutEditingTests {
    private let date = FixedClock.date

    private func started() -> Workout {
        Workout.start(
            routine: .fixture(exercises: [(.benchPress, 2), (.squat, 1)]),
            exercises: [.benchPress, .squat],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
    }

    @Test func 予定のセットに値を入れて完了にできる() throws {
        let workout = started()
        let set = workout.exercises[0].sets[0]

        let updated = try workout.applying(
            .completeSet(setID: set.id, weightKg: 70, reps: 8, source: .manual),
            at: date.addingTimeInterval(60)
        )

        #expect(updated.exercises[0].completedSets.map(\.weightKg) == [70])
        #expect(updated.lastCompletedSet?.set.completedAt == date.addingTimeInterval(60))
    }

    @Test func 範囲外の値では完了にできない() {
        let workout = started()
        let set = workout.exercises[0].sets[0]

        #expect(throws: WorkoutError.invalidReps) {
            try workout.applying(.completeSet(setID: set.id, weightKg: 70, reps: 0, source: .manual), at: date)
        }
    }

    @Test func セットを足すと前回の同じ順番の値が入る() throws {
        let workout = started()
        let previous = PreviousRecord(
            workout: .fixture(plan: [(.benchPress, [(60, 10), (65, 8), (70, 6)])], finished: true),
            exerciseID: Exercise.benchPress.id
        )

        let updated = try workout.applying(.addSet(workoutExerciseID: workout.exercises[0].id), previous: previous, at: date)

        #expect(updated.exercises[0].sets.count == 3)
        #expect(updated.exercises[0].sets[2].weightKg == 70)
        #expect(updated.exercises[0].sets[2].completedAt == nil)
    }

    @Test func セットを消すと番号を振り直す() throws {
        let workout = started()

        let updated = try workout.applying(.removeSet(setID: workout.exercises[0].sets[0].id), at: date)

        #expect(updated.exercises[0].sets.map(\.sortOrder) == [0])
    }

    @Test func 種目を消すと今の種目は最後の種目に移る() throws {
        let workout = started()

        let updated = try workout.applying(.removeExercise(workoutExerciseID: workout.exercises[0].id), at: date)

        #expect(updated.exercises.map(\.exerciseID) == [Exercise.squat.id])
        #expect(updated.exercises[0].sortOrder == 0)
        #expect(updated.activeExerciseID == updated.exercises[0].id)
    }

    @Test func 種目を並べ替えられ端を越えない() throws {
        let workout = started()
        let squat = workout.exercises[1]

        let moved = try workout.applying(.moveExercise(workoutExerciseID: squat.id, offset: -5), at: date)

        #expect(moved.exercises.sorted { $0.sortOrder < $1.sortOrder }.map(\.id) == [squat.id, workout.exercises[0].id])
    }

    @Test func 存在しないセットや種目の編集は失敗する() {
        let workout = started()

        #expect(throws: WorkoutError.setNotFound) { try workout.applying(.removeSet(setID: UUID()), at: date) }
        #expect(throws: WorkoutError.exerciseNotFound) {
            try workout.applying(.removeExercise(workoutExerciseID: UUID()), at: date)
        }
    }

    @Test func 終了すると予定のまま残ったセットと完了の無い種目を捨てる() throws {
        var workout = started()
        workout = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[1].id, weightKg: 70, reps: 8, source: .manual),
            at: date
        )

        let finished = try workout.finished(at: date.addingTimeInterval(60))

        #expect(finished.exercises.count == 1)
        #expect(finished.exercises[0].sets.map(\.sortOrder) == [0])
        #expect(finished.status == .completed)
    }
}

struct SwiftDataRoutineRepositoryTests {
    private func makeRepository() throws -> SwiftDataRoutineRepository {
        SwiftDataRoutineRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
    }

    @Test func 保存したルーティンを並び順どおりに読み出せる() async throws {
        let repository = try makeRepository()
        let chest = Routine.fixture(name: "胸", exercises: [(.benchPress, 3), (.squat, 2)])
        let back = Routine.fixture(name: "背中", muscles: [.back, .biceps])

        try await repository.save(chest)
        try await repository.save(back)

        let all = try await repository.all()
        #expect(all.map(\.name) == ["胸", "背中"])
        #expect(all[0].exercises.map(\.setCount) == [3, 2])
        #expect(all[1].targetMuscles == [.back, .biceps])
    }

    @Test func 編集して保存しても並び順は変わらず種目は置き換わる() async throws {
        let repository = try makeRepository()
        var chest = Routine.fixture(name: "胸", exercises: [(.benchPress, 3)])
        try await repository.save(chest)
        try await repository.save(.fixture(name: "背中"))

        chest.name = "胸の日"
        chest.sortOrder = 99
        chest.exercises = Routine.fixture(exercises: [(.squat, 5)]).exercises
        try await repository.save(chest)

        let all = try await repository.all()
        #expect(all.map(\.name) == ["胸の日", "背中"])
        #expect(all[0].exercises.map(\.exerciseID) == [Exercise.squat.id])
    }

    @Test func 回す順番は保存でき追加と削除とひな形に追従する() async throws {
        let repository = try makeRepository()
        let a = Routine.fixture(name: "A")
        let b = Routine.fixture(name: "B")
        try await repository.save(a)
        try await repository.save(b)
        #expect(try await repository.rotation() == [a.id, b.id])

        try await repository.saveRotation([a.id, b.id, a.id])
        let c = Routine.fixture(name: "C")
        try await repository.save(c)
        #expect(try await repository.rotation() == [a.id, b.id, a.id, c.id])

        try await repository.delete(id: a.id)
        #expect(try await repository.rotation() == [b.id, c.id])

        try await repository.saveRotation([c.id, b.id, c.id])
        try await repository.replaceAll(with: [Routine.fixture(name: "新", sortOrder: 0)])
        let replaced = try await repository.all()
        #expect(try await repository.rotation() == replaced.map(\.id))
    }

    @Test func 並べ替えと削除と置き換えができる() async throws {
        let repository = try makeRepository()
        let a = Routine.fixture(name: "A")
        let b = Routine.fixture(name: "B")
        try await repository.save(a)
        try await repository.save(b)

        try await repository.reorder(ids: [b.id, a.id])
        #expect(try await repository.all().map(\.name) == ["B", "A"])

        try await repository.delete(id: b.id)
        #expect(try await repository.all().map(\.name) == ["A"])

        try await repository.replaceAll(with: [.fixture(name: "X", sortOrder: 0), .fixture(name: "Y", sortOrder: 1)])
        #expect(try await repository.all().map(\.name) == ["X", "Y"])
    }
}

struct Phase2ReviewFixTests {
    private let date = FixedClock.date

    private func started(_ plan: [(Exercise, Int)] = [(.benchPress, 2), (.squat, 1)]) -> Workout {
        Workout.start(
            routine: .fixture(exercises: plan),
            exercises: [.benchPress, .squat, .fixture(id: UUID(), ja: "ダミー")],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
    }

    @Test func 完了済みのセットの値を直せるが回数の空や範囲外にはできない() throws {
        var workout = started()
        let setID = workout.exercises[0].sets[0].id
        workout = try workout.applying(.completeSet(setID: setID, weightKg: 80, reps: 5, source: .manual), at: date)

        let fixed = try workout.applying(.updateSet(setID: setID, weightKg: 82.5, reps: 5), at: date)
        #expect(fixed.exercises[0].sets[0].weightKg == 82.5)
        #expect(fixed.exercises[0].sets[0].completedAt != nil)

        // 重量の空は自重として Domain では受け付け、必須かどうかは画面側で種目の記録方式から決める（#111）。
        let bodyweight = try workout.applying(.updateSet(setID: setID, weightKg: nil, reps: 5), at: date)
        #expect(bodyweight.exercises[0].sets[0].weightKg == nil)
        #expect(bodyweight.exercises[0].sets[0].completedAt != nil)
        #expect(throws: WorkoutError.invalidReps) {
            try workout.applying(.updateSet(setID: setID, weightKg: 80, reps: nil), at: date)
        }
        #expect(throws: WorkoutError.invalidWeight) {
            try workout.applying(.updateSet(setID: setID, weightKg: -1, reps: 5), at: date)
        }
        #expect(throws: WorkoutError.invalidReps) {
            try workout.applying(.updateSet(setID: setID, weightKg: 80, reps: 0), at: date)
        }
    }

    @Test func 予定のセットは値を空にもできる() throws {
        let workout = started()
        let setID = workout.exercises[0].sets[0].id

        let cleared = try workout.applying(.updateSet(setID: setID, weightKg: nil, reps: nil), at: date)

        #expect(cleared.exercises[0].sets[0].weightKg == nil)
    }

    @Test func Siriの記録は同じ種類の予定のセットを埋める() throws {
        var workout = started([(.benchPress, 2)])
        workout = try workout.applying(.setType(setID: workout.exercises[0].sets[0].id, type: .warmup), at: date)

        let (updated, logged) = try workout.loggingSet(.fixture(source: .siri), for: .benchPress, languageCode: "ja", at: date)

        #expect(logged.set.id == workout.exercises[0].sets[1].id)
        #expect(updated.exercises[0].sets[0].completedAt == nil)
        #expect(updated.exercises[0].sets[0].setType == .warmup)
    }

    @Test func 真ん中の種目を消すと隣の種目が今の種目になる() throws {
        var workout = Workout.start(name: "W", at: date)
        let third = Exercise.fixture(ja: "サイドレイズ")
        for exercise in [Exercise.benchPress, .squat, third] {
            (workout, _) = try workout.addingExercise(exercise, languageCode: "ja")
        }
        let middle = workout.exercises[1]
        workout = try workout.applying(.selectExercise(workoutExerciseID: middle.id), at: date)

        let updated = try workout.applying(.removeExercise(workoutExerciseID: middle.id), at: date)

        #expect(updated.activeExercise?.exerciseID == third.id)
        #expect(updated.exercises.map(\.sortOrder) == [0, 1])
    }

    @Test func 取り消したあとのSiriの記録は同じセットに入る() throws {
        var workout = started([(.benchPress, 2)])
        let first = workout.exercises[0].sets[0]
        (workout, _) = try workout.loggingSet(.fixture(reps: 5, source: .siri), for: .benchPress, languageCode: "ja", at: date)
        (workout, _) = try workout.removingLastSet()
        #expect(workout.lastCompletedSet == nil)

        let (updated, logged) = try workout.loggingSet(.fixture(reps: 6, source: .siri), for: .benchPress, languageCode: "ja", at: date)

        #expect(logged.set.id == first.id)
        #expect(updated.exercises[0].sets.count == 2)
        #expect(updated.lastCompletedSet?.set.reps == 6)
    }

    @Test func 複製は最後に並び複製を編集しても元の種目は変わらない() async throws {
        let repository = SwiftDataRoutineRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
        let chest = Routine.fixture(name: "胸", exercises: [(.benchPress, 3), (.squat, 2)], sortOrder: 0)
        let legs = Routine.fixture(name: "脚", sortOrder: 1)
        try await repository.save(chest)
        try await repository.save(legs)
        try await repository.saveRotation([legs.id, chest.id])

        var copy = try await DuplicateRoutineUseCase(routines: repository).execute(chest, copyLabel: "コピー")
        copy.exercises.removeLast()
        try await repository.save(copy)

        #expect(try await repository.all().map(\.name) == ["胸", "脚", "胸 コピー"])
        #expect(try await repository.rotation() == [legs.id, chest.id, copy.id])
        #expect(try await repository.find(id: chest.id)?.exercises.map(\.id) == chest.exercises.map(\.id))
    }

    @Test func ルーティンの種目は保存や削除で取り残されない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let repository = SwiftDataRoutineRepository(modelContainer: container)
        var routine = Routine.fixture(exercises: [(.benchPress, 3), (.squat, 2)])
        try await repository.save(routine)

        routine.exercises = Routine.fixture(exercises: [(.squat, 4)]).exercises
        try await repository.save(routine)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<RoutineExerciseModel>()) == 1)

        try await repository.replaceAll(with: [.fixture(exercises: [(.benchPress, 3)])])
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<RoutineExerciseModel>()) == 1)

        try await repository.delete(id: try await repository.all()[0].id)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<RoutineExerciseModel>()) == 0)
    }

    @Test func 休憩時間の未指定は保存しても未指定のまま残り種目の既定値が使われる() async throws {
        let repository = SwiftDataRoutineRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
        let routine = Routine.fixture(exercises: [(.squat, 2)])
        try await repository.save(routine)

        let loaded = try #require(try await repository.find(id: routine.id))
        let workout = Workout.start(routine: loaded, exercises: [.squat], previousRecords: [:], languageCode: "ja", at: date)

        #expect(loaded.exercises[0].restSeconds == nil)
        #expect(workout.exercises[0].restSeconds == 240)
    }
}

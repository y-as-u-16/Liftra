import Foundation
import Testing
@testable import Liftra

/// 記録中に足した種目の位置と、種目をやる順番（Issue #123）。
struct WorkoutOrderingTests {
    private let start = FixedClock.date
    private let extra = Exercise.fixture(ja: "ローイング", muscleGroup: .back)
    private let another = Exercise.fixture(ja: "サイドレイズ", muscleGroup: .shoulders)

    private func routineWorkout(_ plan: [(Exercise, Int)] = [(.benchPress, 2), (.squat, 2), (.deadlift, 2)]) -> Workout {
        Workout.start(
            routine: Routine.fixture(exercises: plan),
            exercises: plan.map(\.0),
            previousRecords: [:],
            languageCode: "ja",
            at: start
        )
    }

    private func adding(_ exercise: Exercise, to workout: Workout, recentlyAdded: Set<UUID> = []) throws -> Workout {
        try workout.addingPlannedExercise(exercise, previous: nil, recentlyAdded: recentlyAdded, languageCode: "ja")
    }

    private func completing(_ exercise: Exercise, sets count: Int, in workout: Workout) throws -> Workout {
        let target = try #require(workout.exercises.first { $0.exerciseID == exercise.id })
        return try target.sets.prefix(count).reduce(workout) { workout, set in
            try workout.applying(.completeSet(setID: set.id, weightKg: 60, reps: 8, source: .manual), at: start)
        }
    }

    private func id(_ exercise: Exercise, in workout: Workout) throws -> UUID {
        try #require(workout.exercises.first { $0.exerciseID == exercise.id }).id
    }

    private func order(_ workout: Workout) -> [UUID] {
        workout.orderedExercises.map(\.exerciseID)
    }

    // MARK: 足す位置

    @Test func 種目が無ければ先頭に入る() throws {
        let workout = try adding(.squat, to: Workout.start(name: "W", at: start))

        #expect(order(workout) == [Exercise.squat.id])
        #expect(workout.nextSet?.exerciseName == "スクワット")
    }

    @Test func 記録を始める前は足した順に末尾へ並ぶ() throws {
        var workout = Workout.start(name: "W", at: start)
        for exercise in [Exercise.benchPress, .squat, .deadlift] {
            workout = try adding(exercise, to: workout)
        }

        #expect(order(workout) == [Exercise.benchPress.id, Exercise.squat.id, Exercise.deadlift.id])
        #expect(workout.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 記録中に足すと今の種目の次に入り記録と休憩は変わらない() throws {
        let before = try completing(.benchPress, sets: 1, in: routineWorkout())
            .startingRest(at: start)

        let updated = try adding(extra, to: before)

        #expect(order(updated) == [Exercise.benchPress.id, extra.id, Exercise.squat.id, Exercise.deadlift.id])
        #expect(updated.orderedExercises.map(\.sortOrder) == [0, 1, 2, 3])
        #expect(updated.activeExerciseID == before.activeExerciseID)
        #expect(updated.nextSet == before.nextSet)
        #expect(updated.rest == before.rest)
        #expect(updated.exercises.first { $0.exerciseID == Exercise.benchPress.id }?.sets == before.exercises[0].sets)
    }

    @Test func 今の種目を終えていればその次に入り足した種目に移る() throws {
        let workout = try adding(extra, to: completing(.benchPress, sets: 2, in: routineWorkout()))

        #expect(order(workout) == [Exercise.benchPress.id, extra.id, Exercise.squat.id, Exercise.deadlift.id])
        #expect(workout.nextSet?.exerciseName == "ローイング")
    }

    @Test func 種目が1つで途中ならその次に入る() throws {
        let workout = try adding(extra, to: completing(.benchPress, sets: 1, in: routineWorkout([(.benchPress, 2)])))

        #expect(order(workout) == [Exercise.benchPress.id, extra.id])
        #expect(workout.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 全部終わったあとは末尾に入り足した種目に移る() throws {
        var workout = routineWorkout([(.benchPress, 1), (.squat, 1)])
        workout = try completing(.squat, sets: 1, in: workout)
        workout = try completing(.benchPress, sets: 1, in: workout)

        workout = try adding(extra, to: workout)

        #expect(order(workout) == [Exercise.benchPress.id, Exercise.squat.id, extra.id])
        #expect(workout.nextSet?.exerciseName == "ローイング")
    }

    @Test func 続けて足すと足した順に並ぶ() throws {
        var workout = try adding(extra, to: completing(.benchPress, sets: 1, in: routineWorkout()))

        workout = try adding(another, to: workout, recentlyAdded: [try id(extra, in: workout)])

        #expect(order(workout) == [Exercise.benchPress.id, extra.id, another.id, Exercise.squat.id, Exercise.deadlift.id])
    }

    @Test func 三つ続けて足しても足した順に並ぶ() throws {
        let third = Exercise.fixture(ja: "カール")
        var workout = try completing(.benchPress, sets: 1, in: routineWorkout())
        var recent: Set<UUID> = []
        for exercise in [extra, another, third] {
            workout = try adding(exercise, to: workout, recentlyAdded: recent)
            recent.insert(try id(exercise, in: workout))
        }

        #expect(order(workout).prefix(4) == [Exercise.benchPress.id, extra.id, another.id, third.id])
    }

    @Test func 先に足した種目を最後に回していたら今の種目のすぐ次に入る() throws {
        var workout = try adding(extra, to: completing(.benchPress, sets: 1, in: routineWorkout()))
        let extraID = try id(extra, in: workout)
        workout = try workout.applying(.moveExerciseToLast(workoutExerciseID: extraID), at: start)

        workout = try adding(another, to: workout, recentlyAdded: [extraID])

        #expect(order(workout) == [Exercise.benchPress.id, another.id, Exercise.squat.id, Exercise.deadlift.id, extra.id])
    }

    @Test func 記録中に追加済みの種目を選んでも位置は動かない() throws {
        let before = try completing(.benchPress, sets: 1, in: routineWorkout())

        let updated = try adding(.deadlift, to: before)

        #expect(order(updated) == order(before))
        #expect(updated.nextSet?.exerciseName == "デッドリフト")
    }

    // MARK: やる順番

    @Test func 飛ばした種目があっても足した種目が先で飛ばした種目には最後に戻る() throws {
        var workout = try completing(.squat, sets: 1, in: routineWorkout())
        workout = try adding(extra, to: workout)

        #expect(workout.upcomingExercises.map(\.exerciseID) == [
            Exercise.squat.id, extra.id, Exercise.deadlift.id, Exercise.benchPress.id
        ])

        workout = try completing(.squat, sets: 2, in: workout)
        #expect(workout.nextSet?.exerciseName == "ローイング")
        workout = try completing(extra, sets: 1, in: workout)
        #expect(workout.nextSet?.exerciseName == "デッドリフト")
        workout = try completing(.deadlift, sets: 2, in: workout)
        #expect(workout.nextSet?.exerciseName == "ベンチプレス")
        workout = try completing(.benchPress, sets: 2, in: workout)
        #expect(workout.nextSet == nil)
    }

    @Test func Watchに送る順番もiPhoneの次と揃う() throws {
        let workout = try adding(extra, to: completing(.squat, sets: 2, in: routineWorkout([(.benchPress, 1), (.squat, 2)])))

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: start).session)

        #expect(session.upcoming.map(\.exercise.name) == ["ローイング", "ベンチプレス"])
        #expect(session.upcoming.first?.setID == workout.nextSet?.set.id)
    }

    @Test func Watchでも上に飛ばした種目は下の種目の後になる() throws {
        let workout = try completing(.squat, sets: 1, in: routineWorkout([(.benchPress, 1), (.squat, 2), (.deadlift, 1)]))

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: start).session)

        #expect(session.upcoming.map(\.exercise.name) == ["スクワット", "デッドリフト", "ベンチプレス"])
    }

    @Test func 種目が無ければ次は無い() {
        #expect(Workout.start(name: "W", at: start).upcomingExercises.isEmpty)
    }

    // MARK: 次にやる・最後に回す

    @Test func 次にやるで今の種目のすぐ次へ移り今の種目は変わらない() throws {
        let before = try completing(.benchPress, sets: 1, in: routineWorkout())

        let updated = try before.applying(.moveExerciseToNext(workoutExerciseID: id(.deadlift, in: before)), at: start)

        #expect(order(updated) == [Exercise.benchPress.id, Exercise.deadlift.id, Exercise.squat.id])
        #expect(updated.nextSet == before.nextSet)
    }

    @Test func 上に飛ばした種目も次にやるで今の種目の次へ移る() throws {
        let before = try completing(.squat, sets: 1, in: routineWorkout())

        let updated = try before.applying(.moveExerciseToNext(workoutExerciseID: id(.benchPress, in: before)), at: start)

        #expect(order(updated) == [Exercise.squat.id, Exercise.benchPress.id, Exercise.deadlift.id])
    }

    @Test func 次にやるは今の種目とすでに次の種目と終えた種目には出さない() throws {
        let workout = try completing(.benchPress, sets: 2, in: routineWorkout())
        let doneThenMoved = try completing(.squat, sets: 1, in: workout)

        #expect(!workout.canMoveToNext(try id(.benchPress, in: workout)))
        #expect(!workout.canMoveToNext(try id(.squat, in: workout)))
        #expect(workout.canMoveToNext(try id(.deadlift, in: workout)))
        #expect(!doneThenMoved.canMoveToNext(try id(.benchPress, in: workout)))
    }

    @Test func 最後に回すと最後へ移りすでに最後の種目には出さない() throws {
        let before = try completing(.benchPress, sets: 1, in: routineWorkout())
        let squat = try id(.squat, in: before)

        let updated = try before.applying(.moveExerciseToLast(workoutExerciseID: squat), at: start)

        #expect(order(updated) == [Exercise.benchPress.id, Exercise.deadlift.id, Exercise.squat.id])
        #expect(updated.activeExerciseID == before.activeExerciseID)
        #expect(before.canMoveToLast(squat))
        #expect(!updated.canMoveToLast(squat))
    }

    @Test func 今の種目を最後に回すと次の種目へ移り記録は残る() throws {
        let before = try completing(.benchPress, sets: 1, in: routineWorkout())
        let bench = try id(.benchPress, in: before)

        let updated = try before.applying(.moveExerciseToLast(workoutExerciseID: bench), at: start)

        #expect(updated.nextSet?.exerciseName == "スクワット")
        #expect(updated.orderedExercises.last?.sets == before.exercises[0].sets)
    }

    @Test func 飛ばした種目があっても今の種目を最後に回すと下の種目へ移る() throws {
        let before = try completing(.squat, sets: 1, in: routineWorkout())

        let updated = try before.applying(.moveExerciseToLast(workoutExerciseID: id(.squat, in: before)), at: start)

        #expect(updated.upcomingExercises.map(\.exerciseID) == [
            Exercise.deadlift.id, Exercise.benchPress.id, Exercise.squat.id
        ])
    }

    @Test(arguments: [Exercise.benchPress, .squat, .deadlift])
    func 一番下の種目から始めていてもどの種目もやる順番の最後に回せる(target: Exercise) throws {
        let before = try completing(.deadlift, sets: 1, in: routineWorkout())
        let targetID = try id(target, in: before)

        let updated = try before.applying(.moveExerciseToLast(workoutExerciseID: targetID), at: start)

        #expect(updated.upcomingExercises.last?.id == targetID)
        #expect(updated.upcomingExercises.count == 3)
        #expect(!updated.canMoveToLast(targetID))
        #expect(before.canMoveToLast(targetID) == (target.id != Exercise.squat.id))
    }

    @Test func ほかに残りが無ければ今の種目を最後に回しても今の種目のまま() throws {
        var before = try completing(.squat, sets: 1, in: routineWorkout([(.benchPress, 2), (.squat, 1)]))
        before = try completing(.benchPress, sets: 1, in: before)

        let updated = try before.applying(.moveExerciseToLast(workoutExerciseID: id(.benchPress, in: before)), at: start)

        #expect(updated.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 今の種目を終えた後に足すと先に足した種目より前に入る() throws {
        var workout = try adding(extra, to: completing(.benchPress, sets: 1, in: routineWorkout()))
        workout = try completing(.benchPress, sets: 2, in: workout)

        workout = try adding(another, to: workout, recentlyAdded: [try id(extra, in: workout)])

        #expect(order(workout).prefix(3) == [Exercise.benchPress.id, another.id, extra.id])
        #expect(workout.nextSet?.exerciseName == "サイドレイズ")
    }

    @Test func 存在しない種目は動かせない() {
        let workout = routineWorkout()

        #expect(throws: WorkoutError.exerciseNotFound) {
            try workout.applying(.moveExerciseToNext(workoutExerciseID: UUID()), at: start)
        }
        #expect(throws: WorkoutError.exerciseNotFound) {
            try workout.applying(.moveExerciseToLast(workoutExerciseID: UUID()), at: start)
        }
    }
}

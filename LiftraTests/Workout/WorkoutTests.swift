import Foundation
import Testing
@testable import Liftra

struct WorkoutTests {
    private let start = FixedClock.date
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func 種目を追加すると今の種目になり既定の休憩時間が入る() throws {
        let (workout, added) = try Workout.start(name: "W", at: start).addingExercise(.squat, languageCode: "ja")

        #expect(workout.activeExerciseID == added.id)
        #expect(added.exerciseName == "スクワット")
        #expect(added.restSeconds == 240)
        #expect(added.sortOrder == 0)
    }

    @Test func 予定のまま完了していないセットだけを残りとして数える() throws {
        let logged = Workout.fixture(plan: [(.benchPress, [(75, 4), (75, 4)])])
        let bench = try #require(logged.exercises.first)

        let planned = try logged.addingPlannedSet(to: bench.id, previous: nil)

        #expect(logged.unfinishedSetCount == 0)
        #expect(planned.unfinishedSetCount == 1)
        #expect(planned.completedSetCount == 2)
    }

    @Test func 休憩時間の指定が無い種目は180秒になる() throws {
        let (_, added) = try Workout.start(name: "W", at: start).addingExercise(.benchPress, languageCode: "ja")

        #expect(added.restSeconds == Workout.defaultRestSeconds)
    }

    @Test func 同じ種目を追加しても重複させず今の種目に戻すだけ() throws {
        let (first, bench) = try Workout.start(name: "W", at: start).addingExercise(.benchPress, languageCode: "ja")
        let (second, _) = try first.addingExercise(.squat, languageCode: "ja")

        let (third, again) = try second.addingExercise(.benchPress, languageCode: "ja")

        #expect(third.exercises.count == 2)
        #expect(again.id == bench.id)
        #expect(third.activeExerciseID == bench.id)
    }

    @Test func セットを記録すると種目ごとにセット番号が振られる() throws {
        var workout = Workout.start(name: "W", at: start)
        (workout, _) = try workout.loggingSet(.fixture(reps: 1), for: .benchPress, languageCode: "ja", at: at(1))
        (workout, _) = try workout.loggingSet(.fixture(reps: 2), for: .squat, languageCode: "ja", at: at(2))
        let (updated, logged) = try workout.loggingSet(.fixture(reps: 3), for: .benchPress, languageCode: "ja", at: at(3))

        let bench = try #require(updated.exercises.first { $0.exerciseID == Exercise.benchPress.id })
        #expect(bench.sets.map(\.reps) == [1, 3])
        #expect(bench.sets.map(\.sortOrder) == [0, 1])
        #expect(logged.exerciseName == "ベンチプレス")
        #expect(updated.activeExerciseID == bench.id)
        #expect(updated.completedSetCount == 3)
    }

    @Test(arguments: [(-1.0, 4), (1000.5, 4), (75.0, 0), (75.0, 1000)])
    func 範囲外の重量や回数は記録しない(weight: Double, reps: Int) {
        let workout = Workout.start(name: "W", at: start)

        #expect(throws: WorkoutError.self) {
            try workout.loggingSet(.fixture(weightKg: weight, reps: reps), for: .benchPress, languageCode: "ja", at: at(1))
        }
    }

    @Test func 今の種目が無いと重量と回数だけでは記録できない() {
        #expect(throws: WorkoutError.noCurrentExercise) {
            try Workout.start(name: "W", at: start).loggingSetForActiveExercise(.fixture(), at: at(1))
        }
    }

    @Test func 今の種目に重量と回数だけで記録できる() throws {
        let (workout, _) = try Workout.start(name: "W", at: start).addingExercise(.squat, languageCode: "ja")

        let (_, logged) = try workout.loggingSetForActiveExercise(.fixture(weightKg: 100, reps: 5), at: at(1))

        #expect(logged.exerciseID == Exercise.squat.id)
        #expect(logged.set.weightKg == 100)
    }

    @Test func 最後のセットは並び順ではなく完了時刻で決まる() throws {
        var workout = Workout.start(name: "W", at: start)
        (workout, _) = try workout.loggingSet(.fixture(reps: 1), for: .benchPress, languageCode: "ja", at: at(1))
        (workout, _) = try workout.loggingSet(.fixture(reps: 2), for: .squat, languageCode: "ja", at: at(2))
        (workout, _) = try workout.loggingSet(.fixture(reps: 3), for: .benchPress, languageCode: "ja", at: at(3))

        #expect(workout.lastCompletedSet?.set.reps == 3)
        #expect(workout.lastCompletedSet?.exerciseID == Exercise.benchPress.id)
    }

    @Test func 取り消すと最後のセットの完了を外し値を残して予定に戻す() throws {
        var workout = Workout.start(name: "W", at: start)
        (workout, _) = try workout.loggingSet(.fixture(reps: 1), for: .benchPress, languageCode: "ja", at: at(1))
        (workout, _) = try workout.loggingSet(.fixture(reps: 2), for: .benchPress, languageCode: "ja", at: at(2))
        (workout, _) = try workout.loggingSet(.fixture(reps: 3), for: .squat, languageCode: "ja", at: at(3))

        let (updated, removed) = try workout.removingLastSet()

        #expect(removed.set.reps == 3)
        #expect(updated.completedSetCount == 2)
        let squat = try #require(updated.exercises.first { $0.exerciseID == Exercise.squat.id })
        #expect(squat.completedSets.isEmpty)
        #expect(squat.sets.first?.reps == 3)
        #expect(squat.sets.first?.completedAt == nil)
    }

    @Test func セットが無いと取り消せない() {
        #expect(throws: WorkoutError.noSetToUndo) {
            try Workout.start(name: "W", at: start).removingLastSet()
        }
    }

    @Test func セットがあれば完了として終わる() throws {
        let finished = try Workout.fixture(startedAt: start).finished(at: at(3600))

        #expect(finished.status == .completed)
        #expect(finished.finishedAt == at(3600))
        #expect(finished.duration(until: at(99_999)) == 3600)
    }

    @Test func セットが無いまま終えると中止になる() throws {
        let finished = try Workout.start(name: "W", at: start).finished(at: at(60))

        #expect(finished.status == .cancelled)
    }

    @Test func 終了したトレーニングには記録も終了もできない() throws {
        let finished = try Workout.fixture(startedAt: start).finished(at: at(60))

        #expect(throws: WorkoutError.noActiveWorkout) {
            try finished.loggingSet(.fixture(), for: .benchPress, languageCode: "ja", at: at(120))
        }
        #expect(throws: WorkoutError.noActiveWorkout) {
            try finished.finished(at: at(120))
        }
    }

    @Test func 前回のトレーニングのセットを今回のトレーニングで繰り返せる() throws {
        let previous = Workout.fixture(startedAt: start, plan: [(.squat, [(100, 5)])], finished: true)
        let last = try #require(previous.lastCompletedSet)

        let (today, logged) = try Workout.start(name: "W", at: at(86_400)).repeating(last, source: .siri, at: at(86_460))

        #expect(today.exercises.map(\.exerciseID) == [Exercise.squat.id])
        #expect(logged.set.weightKg == 100)
        #expect(logged.set.reps == 5)
        #expect(logged.set.source == .siri)
    }
}

struct WeeklySummaryTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    // 2026-12-02（水）12:00 UTC
    private let now = Date(timeIntervalSince1970: 1_796_212_800)

    private func workout(daysFromNow days: Double, finished: Bool = true, withSets: Bool = true) -> Workout {
        let start = now.addingTimeInterval(days * 86_400)
        if withSets {
            return Workout.fixture(startedAt: start, finished: finished)
        }
        return try! Workout.start(name: "W", at: start).finished(at: start)
    }

    @Test func 今週に完了したトレーニングだけを数える() {
        let workouts = [
            workout(daysFromNow: -1),
            workout(daysFromNow: -2),
            workout(daysFromNow: -3),
            workout(daysFromNow: -1, withSets: false),
        ]

        let summary = WeeklySummary.make(finishedWorkouts: workouts, goal: 4, now: now, calendar: calendar)

        // 月曜始まりなので、3日前（日曜）は先週。中止は数えない。
        #expect(summary.workoutCount == 2)
        #expect(summary.goal == 4)
        #expect(summary.trainedWeekdays == [2, 3])
    }

    @Test func 曜日は週の初日から並ぶ() {
        let summary = WeeklySummary.make(finishedWorkouts: [], now: now, calendar: calendar)

        #expect(summary.weekdays == [2, 3, 4, 5, 6, 7, 1])
        #expect(summary.goal == WeeklySummary.defaultGoal)
    }
}

struct PreviousRecordTests {
    @Test func 対象種目の完了セットをセット順に返す() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(75, 4), (77.5, 3)]), (.squat, [(100, 5)])], finished: true)

        let record = try #require(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id))

        #expect(record.sets.map(\.weightKg) == [75, 77.5])
        #expect(record.workoutDate == workout.startedAt)
    }

    @Test func 前回より多くセットを組んだら最後のセットの値を使う() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(75, 4), (77.5, 3)])], finished: true)
        let record = try #require(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id))

        #expect(record.matchingSet(type: .normal, ordinal: 0)?.weightKg == 75)
        #expect(record.matchingSet(type: .normal, ordinal: 5)?.weightKg == 77.5)
    }

    @Test func 対象種目のセットが無ければ前回記録は無い() {
        let workout = Workout.fixture(plan: [(.squat, [(100, 5)])], finished: true)

        #expect(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id) == nil)
    }
}

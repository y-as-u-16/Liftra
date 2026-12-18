import Foundation
import Testing
@testable import Liftra

struct WatchSnapshotBuilderTests {
    private let date = FixedClock.date

    /// 前回 57.5kg×10・60kg×8 のベンチプレスを、3セットのルーティンで始めて1セット記録した状態。
    private func benchWorkout() throws -> (Workout, PreviousRecord) {
        let last = Workout.fixture(plan: [(.benchPress, [(57.5, 10), (60, 8)])], finished: true)
        let previous = try #require(PreviousRecord(workout: last, exerciseID: Exercise.benchPress.id))
        let routine = Routine.fixture(exercises: [(.benchPress, 3)])
        var workout = Workout.start(
            routine: routine,
            exercises: [.benchPress],
            previousRecords: [Exercise.benchPress.id: previous],
            languageCode: "ja",
            at: date
        )
        workout = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 10, source: .manual),
            at: date
        )
        return (workout, previous)
    }

    @Test func 実施していなければ開始前の表示内容を送る() {
        let snapshot = WatchSnapshotBuilder.snapshot(for: nil, previous: [:], now: date)

        #expect(snapshot.session == nil)
        #expect(snapshot.sentAt == date)
    }

    @Test func 終えたトレーニングは実施していないものとして送る() {
        let finished = Workout.fixture(finished: true)

        #expect(WatchSnapshotBuilder.snapshot(for: finished, previous: [:], now: date).session == nil)
    }

    @Test func 次のセットの種目と何セット目かと休憩の時刻を送る() throws {
        let (workout, previous) = try benchWorkout()
        let rest = try #require(workout.rest)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.benchPress.id: previous], now: date).session)

        #expect(session.title == workout.name)
        #expect(session.upcoming.first?.exercise.name == "ベンチプレス")
        let next = try #require(session.upcoming.first)
        #expect(next.progressText == String(localized: RestMessages.progress(workout)))
        #expect(next.progressText.contains("2"))
        #expect(next.progressText.contains("3"))
        #expect(session.rest == WatchSnapshot.Rest(startedAt: rest.startedAt, endsAt: rest.endsAt))
    }

    @Test func 次のセットの重量と回数と同じ順番の前回値を送る() throws {
        let (workout, previous) = try benchWorkout()
        let next = try #require(workout.nextSet?.set)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.benchPress.id: previous], now: date).session)

        #expect(session.upcoming.first?.weightKg == next.weightKg)
        #expect(session.upcoming.first?.reps == next.reps)
        #expect(session.upcoming.map(\.exercise.name) == ["ベンチプレス", "ベンチプレス"])
        #expect(session.last?.text == "ベンチプレス " + String(localized: SetMessages.summary(weightKg: 60, reps: 10)))
        // 2セット目の前回値は、前回の2セット目（60kg × 8回）。
        #expect(session.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 60, reps: 8)))
    }

    /// 前回: ウォームアップ 40kg×10 のあと、本番 57.5kg×10・60kg×8・62.5kg×6。
    private func previousWithWarmup() throws -> PreviousRecord {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let sets: [(Double, Int, SetType)] = [(40, 10, .warmup), (57.5, 10, .normal), (60, 8, .normal), (62.5, 6, .normal)]
        var last = Workout.start(name: "Workout", at: start)
        for (offset, (weight, reps, type)) in sets.enumerated() {
            (last, _) = try last.loggingSet(
                SetInput(weightKg: weight, reps: reps, setType: type, source: .manual),
                for: .benchPress,
                languageCode: "ja",
                at: start.addingTimeInterval(Double(offset + 1) * 60)
            )
        }
        last = try last.finished(at: start.addingTimeInterval(600))
        return try #require(PreviousRecord(workout: last, exerciseID: Exercise.benchPress.id))
    }

    /// 今回: 4セットのうち1セット目をウォームアップにしたベンチプレス。
    private func workoutWithWarmup(previous: PreviousRecord) throws -> Workout {
        let workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 4)]),
            exercises: [.benchPress],
            previousRecords: [Exercise.benchPress.id: previous],
            languageCode: "ja",
            at: date
        )
        return try workout.applying(.setType(setID: workout.exercises[0].sets[0].id, type: .warmup), at: date)
    }

    @Test func ウォームアップを除いて数えた同じ順番の本番セットを前回値にする() throws {
        let previous = try previousWithWarmup()
        var workout = try workoutWithWarmup(previous: previous)
        for index in 0..<2 {
            workout = try workout.applying(
                .completeSet(setID: workout.exercises[0].sets[index].id, weightKg: 60, reps: 10, source: .manual),
                at: date
            )
        }

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.benchPress.id: previous], now: date).session)

        // 次は本番の2セット目。通し番号で数えた3つ目（62.5kg × 6回）ではなく、前回の本番2セット目。
        #expect(session.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 60, reps: 8)))
    }

    @Test func 次がウォームアップなら前回のウォームアップを前回値にする() throws {
        let previous = try previousWithWarmup()
        let workout = try workoutWithWarmup(previous: previous)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.benchPress.id: previous], now: date).session)

        #expect(session.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 40, reps: 10)))
    }

    @Test func 別の種目に切り替えたらその種目の名前と前回値を送る() throws {
        let lastSquat = Workout.fixture(plan: [(.squat, [(100, 5)])], finished: true)
        let squatPrevious = try #require(PreviousRecord(workout: lastSquat, exerciseID: Exercise.squat.id))
        var workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 2), (.squat, 1)]),
            exercises: [.benchPress, .squat],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        workout = try workout.applying(.selectExercise(workoutExerciseID: workout.exercises[1].id), at: date)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.squat.id: squatPrevious], now: date).session)

        // 前回の記録を読む種目もスクワットでないと、ベンチプレスの記録を探しに行く。
        #expect(WatchSnapshotBuilder.nextExercise(of: workout)?.exerciseID == Exercise.squat.id)
        #expect(session.upcoming.first?.exercise.name == "スクワット")
        #expect(session.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 100, reps: 5)))
    }

    @Test(arguments: [(nil, 10), (60, nil)] as [(Double?, Int?)])
    func 重量か回数が決まっておらず前回も無ければ空のまま送る(weightKg: Double?, reps: Int?) throws {
        var workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 2)]),
            exercises: [.benchPress],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        workout = try workout.applying(
            .updateSet(setID: workout.exercises[0].sets[0].id, weightKg: weightKg, reps: reps),
            at: date
        )

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session)

        #expect(session.upcoming.first?.exercise.name == "ベンチプレス")
        #expect(session.upcoming.first?.weightKg == weightKg)
        #expect(session.upcoming.first?.reps == reps)
    }

    @Test func 前回の記録が無ければ前回値は送らない() throws {
        let (workout, _) = try benchWorkout()

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session)

        #expect(session.upcoming.first?.previousText == nil)
    }

    /// 食い違うと、記録した直後に調整し始めた次のセットの表示が、iPhone の返事で変わってしまう。
    @Test(arguments: [nil, 60] as [Double?])
    func 記録した直後のWatchの先取りがiPhoneの返事と一致する(plannedKg: Double?) throws {
        var workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 3)]),
            exercises: [.benchPress],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        for set in workout.exercises[0].sets {
            workout = try workout.applying(.updateSet(setID: set.id, weightKg: plannedKg, reps: 8), at: date)
        }
        let before = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session)
        let next = try #require(before.upcoming.first)
        let command = WatchCommand(
            id: UUID(), issuedAt: date, workoutID: workout.id,
            action: .logSet(next.exercise, kind: next.kind, weightKg: 40, reps: 8)
        )
        let input = SetInput(weightKg: 40, reps: 8, source: .appleWatch)
        let (logged, _) = try workout.loggingSetForActiveExercise(input, at: date)
        let after = try #require(WatchSnapshotBuilder.snapshot(for: logged, previous: [:], now: date).session)

        #expect(before.applying([command]).upcoming == after.upcoming)
        #expect(after.upcoming.map(\.weightKg) == [plannedKg, plannedKg].map { $0.map { _ in 40 } })
    }

    @Test func 同じ内容のウォームアップが続いても見分けられる() throws {
        var workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 3)]),
            exercises: [.benchPress],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        let sets = workout.exercises[0].sets
        for set in sets.prefix(2) {
            workout = try workout.applying(.setType(setID: set.id, type: .warmup), at: date)
        }

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session)

        #expect(session.upcoming.map(\.setID) == sets.map(\.id))
    }

    @Test func 直前のセットは前回と同じと取り消しに要る値ごと送る() throws {
        let (workout, _) = try benchWorkout()
        let exercise = workout.exercises[0]

        let last = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session?.last)

        #expect(last.recordedAt == date)
        #expect(last.repeatAction == .logSet(
            WatchExercise(workoutExerciseID: exercise.id, exerciseID: exercise.exerciseID, name: exercise.exerciseName),
            kind: "normal", weightKg: 60, reps: 10
        ))
    }

    @Test func 休憩が終わっていれば休憩の時刻は送らない() throws {
        let (workout, previous) = try benchWorkout()
        let rest = try #require(workout.rest)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.benchPress.id: previous], now: rest.endsAt).session)

        #expect(session.rest == nil)
    }

    @Test func 予定のセットが残っていなければ完了したセット数を送る() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(60, 10), (60, 8)])])

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: [:], now: date).session)

        #expect(session.upcoming.isEmpty)
        #expect(session.upcoming.first?.previousText == nil)
        #expect(session.doneText == String(localized: RestMessages.progress(workout)))
        #expect(session.doneText.contains("2"))
    }
}

struct WatchSnapshotOrderTests {
    private func snapshot(at seconds: TimeInterval) -> WatchSnapshot {
        WatchSnapshot(sentAt: Date(timeIntervalSince1970: seconds), session: nil)
    }

    @Test func 手元より前に送られたものは古いとみなす() {
        #expect(snapshot(at: 100).isOlder(than: snapshot(at: 101)))
    }

    @Test func 手元より後に送られたものは古くない() {
        #expect(!snapshot(at: 101).isOlder(than: snapshot(at: 100)))
    }

    @Test func 同じ時刻に送られたものは古くない() {
        #expect(!snapshot(at: 100).isOlder(than: snapshot(at: 100)))
    }
}

struct WatchSyncPayloadTests {
    private static let exercise = WatchExercise(workoutExerciseID: UUID(), exerciseID: UUID(), name: "ベンチプレス")

    @Test func スナップショットは辞書に包んでも同じ値に戻る() throws {
        let snapshot = WatchSnapshot(
            sentAt: Date(timeIntervalSince1970: 1_800_000_000),
            session: WatchSnapshot.Session(
                workoutID: UUID(),
                title: "Push",
                upcoming: [WatchSnapshot.UpcomingSet(
                    setID: UUID(),
                    exercise: Self.exercise,
                    kind: "normal",
                    progressText: "セット 2 / 3",
                    weightKg: 60,
                    reps: nil,
                    carriesWeight: true,
                    previousText: "前回 57.5kg × 10回"
                )],
                doneText: "1セット完了",
                last: WatchSnapshot.LastSet(
                    exercise: Self.exercise, kind: "normal", weightKg: 60, reps: 10,
                    recordedAt: Date(timeIntervalSince1970: 1_800_000_000), text: "ベンチプレス 60kg × 10回"
                ),
                rest: WatchSnapshot.Rest(
                    startedAt: Date(timeIntervalSince1970: 1_800_000_000),
                    endsAt: Date(timeIntervalSince1970: 1_800_000_090)
                )
            ),
            receipts: [WatchReceipt(commandID: UUID(), failure: "理由"), WatchReceipt(commandID: UUID(), failure: nil)]
        )

        let dictionary = try WatchSyncPayload.dictionary(for: snapshot)

        #expect(WatchSyncPayload.snapshot(from: dictionary) == snapshot)
    }

    @Test func 実施していないスナップショットも同じ値に戻る() throws {
        let snapshot = WatchSnapshot(sentAt: Date(timeIntervalSince1970: 1_800_000_000), session: nil)

        #expect(WatchSyncPayload.snapshot(from: try WatchSyncPayload.dictionary(for: snapshot)) == snapshot)
    }

    @Test func 問い合わせは辞書に包んでも同じ値に戻る() throws {
        #expect(WatchSyncPayload.request(from: try WatchSyncPayload.dictionary(for: .snapshot)) == .snapshot)
        #expect(WatchRequest.snapshot.commands == nil)
    }

    @Test func 形の合わない値は捨てる() {
        #expect(WatchSyncPayload.snapshot(from: [:]) == nil)
        #expect(WatchSyncPayload.snapshot(from: [WatchSyncPayload.snapshotKey: "text"]) == nil)
        #expect(WatchSyncPayload.snapshot(from: [WatchSyncPayload.snapshotKey: Data("{}".utf8)]) == nil)
        #expect(WatchSyncPayload.request(from: [WatchSyncPayload.snapshotKey: Data()]) == nil)
    }

    @Test(arguments: [
        WatchCommand.Action.logSet(exercise, kind: "normal", weightKg: 62.5, reps: 8),
        .undoSet(recordedAt: Date(timeIntervalSince1970: 1_800_000_000)),
        .skipRest,
        .extendRest,
    ])
    func 命令はIDと時刻ごと同じ値に戻る(action: WatchCommand.Action) throws {
        let command = WatchCommand(
            id: UUID(), issuedAt: Date(timeIntervalSince1970: 1_800_000_000), workoutID: UUID(), action: action
        )

        let dictionary = try WatchSyncPayload.dictionary(for: .run([command]))

        #expect(WatchSyncPayload.request(from: dictionary)?.commands == [command])
    }

    /// 上限いっぱいでも sendMessage の大きさの制限（約 65KB）に収まらないと、圏外の記録がいつまでも届かない。
    @Test func 一度に送る命令は送れる大きさに収まる() throws {
        let long = WatchExercise(
            workoutExerciseID: UUID(), exerciseID: UUID(), name: String(repeating: "種", count: 40)
        )
        let commands = (0..<WatchCommandQueue.batchLimit).map { _ in
            WatchCommand(
                id: UUID(), issuedAt: .now, workoutID: UUID(),
                action: .logSet(long, kind: "normal", weightKg: 102.25, reps: 100)
            )
        }

        let data = try #require(WatchSyncPayload.dictionary(for: .run(commands))[WatchSyncPayload.requestKey] as? Data)

        #expect(data.count < 60_000)
    }
}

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
        let snapshot = WatchSnapshotBuilder.snapshot(for: nil, previous: nil, now: date)

        #expect(snapshot.session == nil)
        #expect(snapshot.sentAt == date)
    }

    @Test func 終えたトレーニングは実施していないものとして送る() {
        let finished = Workout.fixture(finished: true)

        #expect(WatchSnapshotBuilder.snapshot(for: finished, previous: nil, now: date).session == nil)
    }

    @Test func 次のセットの種目と何セット目かと休憩の時刻を送る() throws {
        let (workout, previous) = try benchWorkout()
        let rest = try #require(workout.rest)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: date).session)

        #expect(session.title == workout.name)
        #expect(session.exerciseName == "ベンチプレス")
        #expect(session.progressText == String(localized: RestMessages.progress(workout)))
        #expect(session.progressText.contains("2"))
        #expect(session.progressText.contains("3"))
        #expect(session.rest == WatchSnapshot.Rest(startedAt: rest.startedAt, endsAt: rest.endsAt))
    }

    @Test func 次のセットの重量と回数と同じ順番の前回値を送る() throws {
        let (workout, previous) = try benchWorkout()
        let next = try #require(workout.nextSet?.set)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: date).session)

        #expect(session.nextSetText == String(localized: SetMessages.summary(next)))
        // 2セット目の前回値は、前回の2セット目（60kg × 8回）。
        #expect(session.previousText == String(localized: SetMessages.previous(weightKg: 60, reps: 8)))
    }

    @Test func 前回の記録が無ければ前回値は送らない() throws {
        let (workout, _) = try benchWorkout()

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: nil, now: date).session)

        #expect(session.previousText == nil)
    }

    @Test func 休憩が終わっていれば休憩の時刻は送らない() throws {
        let (workout, previous) = try benchWorkout()
        let rest = try #require(workout.rest)

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: rest.endsAt).session)

        #expect(session.rest == nil)
    }

    @Test func 予定のセットが残っていなければ完了したセット数を送る() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(60, 10), (60, 8)])])

        let session = try #require(WatchSnapshotBuilder.snapshot(for: workout, previous: nil, now: date).session)

        #expect(session.exerciseName == nil)
        #expect(session.nextSetText == nil)
        #expect(session.previousText == nil)
        #expect(session.progressText == String(localized: RestMessages.progress(workout)))
        #expect(session.progressText.contains("2"))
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
    @Test func スナップショットは辞書に包んでも同じ値に戻る() throws {
        let snapshot = WatchSnapshot(
            sentAt: Date(timeIntervalSince1970: 1_800_000_000),
            session: WatchSnapshot.Session(
                title: "Push",
                exerciseName: "ベンチプレス",
                progressText: "セット 2 / 3",
                nextSetText: "60kg × 10回",
                previousText: "前回 57.5kg × 10回",
                rest: WatchSnapshot.Rest(
                    startedAt: Date(timeIntervalSince1970: 1_800_000_000),
                    endsAt: Date(timeIntervalSince1970: 1_800_000_090)
                )
            )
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
    }

    @Test func 形の合わない値は捨てる() {
        #expect(WatchSyncPayload.snapshot(from: [:]) == nil)
        #expect(WatchSyncPayload.snapshot(from: [WatchSyncPayload.snapshotKey: "text"]) == nil)
        #expect(WatchSyncPayload.snapshot(from: [WatchSyncPayload.snapshotKey: Data("{}".utf8)]) == nil)
        #expect(WatchSyncPayload.request(from: [WatchSyncPayload.snapshotKey: Data()]) == nil)
    }

    @Test(arguments: [
        WatchCommand.Action.logSet(weightKg: 62.5, reps: 8),
        .repeatLastSet,
        .undoLastSet,
        .skipRest,
        .extendRest,
    ])
    func 命令はIDと時刻ごと同じ値に戻る(action: WatchCommand.Action) throws {
        let command = WatchCommand(id: UUID(), issuedAt: Date(timeIntervalSince1970: 1_800_000_000), action: action)

        let data = try JSONEncoder().encode(command)

        #expect(try JSONDecoder().decode(WatchCommand.self, from: data) == command)
    }
}

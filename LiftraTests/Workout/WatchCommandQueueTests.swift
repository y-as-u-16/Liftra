import Foundation
import Testing
@testable import Liftra

private let workoutID = UUID()
private let bench = WatchExercise(workoutExerciseID: UUID(), exerciseID: UUID(), name: "ベンチプレス")
private let squat = WatchExercise(workoutExerciseID: UUID(), exerciseID: UUID(), name: "スクワット")

private func command(_ action: WatchCommand.Action, workoutID: UUID = workoutID) -> WatchCommand {
    WatchCommand(id: UUID(), issuedAt: FixedClock.date, workoutID: workoutID, action: action)
}

private func log(_ exercise: WatchExercise) -> WatchCommand {
    command(.logSet(exercise, kind: "normal", weightKg: 60, reps: 10))
}

struct WatchCommandQueueTests {
    @Test func 受領が届くまで命令を順番どおりに残す() {
        let (first, second) = (log(bench), command(.undoLastSet))
        let queue = WatchCommandQueue().appending(first).appending(second)

        #expect(queue.batch == [first, second])
        let resolved = queue.resolving([WatchReceipt(commandID: first.id, failure: nil)])
        #expect(resolved.queue.batch == [second])
        #expect(resolved.resolvedIDs == [first.id])
        #expect(resolved.failures.isEmpty)
    }

    @Test func 反映できなかった理由は一度だけ返す() {
        let failed = log(bench)
        let receipt = WatchReceipt(commandID: failed.id, failure: "終了しています")

        let resolved = WatchCommandQueue().appending(failed).resolving([receipt, receipt])

        #expect(resolved.failures == ["終了しています"])
        #expect(resolved.queue.resolving([receipt]).failures.isEmpty)
    }

    @Test func OSに預けた命令は二重に預けないが即時の送信では先頭から送る() {
        let (first, second) = (log(bench), log(bench))
        let queue = WatchCommandQueue().appending(first).markingHandedOver([first.id]).appending(second)

        #expect(queue.waitingForHandOver == [second])
        #expect(queue.batch == [first, second])
    }

    @Test func 一度に送る数を上限で抑える() {
        let queue = (0..<WatchCommandQueue.batchLimit + 1).reduce(WatchCommandQueue()) { queue, _ in queue.appending(log(bench)) }

        #expect(queue.batch.count == WatchCommandQueue.batchLimit)
        #expect(queue.batch.first == queue.commands.first)
    }

    @Test func アプリを閉じても同じ列に戻せる() throws {
        let queue = WatchCommandQueue().appending(log(bench)).appending(command(.skipRest))

        #expect(try JSONDecoder().decode(WatchCommandQueue.self, from: JSONEncoder().encode(queue)) == queue)
    }
}

/// 圏外で記録したときに Watch に出す内容。
struct WatchSessionProjectionTests {
    private func upcoming(_ exercise: WatchExercise, _ number: Int) -> WatchSnapshot.UpcomingSet {
        WatchSnapshot.UpcomingSet(
            exercise: exercise, kind: "normal", progressText: "\(number)", weightKg: 60, reps: 10,
            carriesWeight: true, previousText: nil
        )
    }

    private func session(last: WatchSnapshot.LastSet? = nil) -> WatchSnapshot.Session {
        WatchSnapshot.Session(
            workoutID: workoutID,
            title: "Push",
            upcoming: [upcoming(bench, 1), upcoming(bench, 2), upcoming(squat, 1)],
            doneText: "",
            last: last,
            rest: WatchSnapshot.Rest(startedAt: FixedClock.date, endsAt: FixedClock.date.addingTimeInterval(90))
        )
    }

    @Test func 未反映の命令が無ければそのまま出す() {
        #expect(session().applying([]) == session())
    }

    @Test func 記録するたびに次のセットと次の種目へ進む() {
        let once = session().applying([log(bench)])
        #expect(once.upcoming.map(\.progressText) == ["2", "1"])
        #expect(once.rest == nil)
        #expect(once.last?.workoutExerciseID == bench.workoutExerciseID)

        #expect(session().applying([log(bench), log(bench)]).upcoming.map(\.exercise) == [squat])
        #expect(session().applying([log(bench), log(bench), log(squat)]).upcoming.isEmpty)
    }

    @Test func 前回と同じは直前の種目の予定だけを進める() {
        // 直前がスクワットなら、次に出ているベンチプレスの予定は埋まらない。
        let last = WatchSnapshot.LastSet(workoutExerciseID: squat.workoutExerciseID, text: nil)

        #expect(session(last: last).applying([command(.repeatLastSet)]).upcoming.map(\.exercise) == [bench, bench])
    }

    @Test func 重さを変えて記録すると同じ種目の残りの予定にも引き継ぐ() {
        let heavier = command(.logSet(bench, kind: "normal", weightKg: 65, reps: 8))

        #expect(session().applying([heavier]).upcoming.map(\.weightKg) == [65, 60])
        #expect(session().applying([heavier, command(.undoLastSet)]).upcoming == session().upcoming)
    }

    @Test func 取り消すと直前に進めた分だけ戻る() {
        let undone = session().applying([log(bench), log(bench), command(.undoLastSet)])

        #expect(undone.upcoming.map(\.progressText) == ["2", "1"])
        #expect(undone.last?.workoutExerciseID == bench.workoutExerciseID)
        #expect(session().applying([log(bench), command(.undoLastSet)]).last == nil)
    }

    @Test func 反映済みのセットの取り消しは予定を変えない() {
        let last = WatchSnapshot.LastSet(workoutExerciseID: bench.workoutExerciseID, text: "x")
        let undone = session(last: last).applying([command(.undoLastSet)])

        #expect(undone.upcoming == session().upcoming)
        #expect(undone.last == nil)
    }

    @Test func 休憩のスキップで休憩だけが消える() {
        let skipped = session().applying([command(.skipRest)])

        #expect(skipped.rest == nil)
        #expect(skipped.upcoming == session().upcoming)
    }

    @Test func 別のトレーニングへの命令は重ねない() {
        let other = command(.logSet(bench, kind: "normal", weightKg: 60, reps: 10), workoutID: UUID())

        #expect(session().applying([other]) == session())
    }
}

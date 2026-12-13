import Foundation
import Synchronization
import Testing
@testable import Liftra

struct WatchSnapshotProviderTests {
    private struct ReadError: Error {}

    private let date = FixedClock.date

    /// 前回 57.5kg×10・60kg×8 のベンチプレスを、3セットのルーティンで始めた状態。
    private func benchWorkout() throws -> (Workout, PreviousRecord) {
        let last = Workout.fixture(plan: [(.benchPress, [(57.5, 10), (60, 8)])], finished: true)
        let previous = try #require(PreviousRecord(workout: last, exerciseID: Exercise.benchPress.id))
        let workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 3)]),
            exercises: [.benchPress],
            previousRecords: [Exercise.benchPress.id: previous],
            languageCode: "ja",
            at: date
        )
        return (workout, previous)
    }

    private func provider(
        active: @escaping @Sendable () async throws -> Workout?,
        previous: @escaping @Sendable (UUID) async throws -> PreviousRecord? = { _ in nil }
    ) -> WatchSnapshotProvider {
        WatchSnapshotProvider(activeWorkout: active, previousRecord: previous, now: { FixedClock.date })
    }

    @Test func 実施中のトレーニングを読んで前回値ごと表示内容にする() async throws {
        let (workout, previous) = try benchWorkout()
        let provider = provider(active: { workout }, previous: { _ in previous })

        let session = try #require(await provider.current()?.session)

        #expect(session.exerciseName == "ベンチプレス")
        #expect(session.previousText == String(localized: SetMessages.previous(weightKg: 57.5, reps: 10)))
    }

    @Test func 実施していなければ開始前の表示内容を返す() async throws {
        let snapshot = try #require(await provider(active: { nil }).current())

        #expect(snapshot.session == nil)
    }

    @Test func 実施中のトレーニングを読めなければ何も返さない() async {
        let provider = provider(active: { throw ReadError() })

        #expect(await provider.current() == nil)
    }

    @Test func 前回値を読めなくても今のトレーニングの表示内容は返す() async throws {
        let (workout, _) = try benchWorkout()
        let provider = provider(active: { workout }, previous: { _ in throw ReadError() })

        let session = try #require(await provider.current()?.session)

        #expect(session.exerciseName == "ベンチプレス")
        #expect(session.previousText == nil)
    }

    @Test func 同じトレーニングの同じ種目では前回の記録を一度だけ読む() async throws {
        let (workout, previous) = try benchWorkout()
        let reads = Mutex(0)
        let provider = provider(active: { workout }, previous: { _ in
            reads.withLock { $0 += 1 }
            return previous
        })

        let first = await provider.snapshot(for: workout)
        let second = await provider.snapshot(for: workout)

        #expect(reads.withLock { $0 } == 1)
        #expect(second.session?.previousText == first.session?.previousText)
        #expect(second.session?.previousText != nil)
    }

    @Test func 前回の記録が無いことも覚えて読み直さない() async throws {
        let (workout, _) = try benchWorkout()
        let reads = Mutex(0)
        let provider = provider(active: { workout }, previous: { _ in
            reads.withLock { $0 += 1 }
            return nil
        })

        _ = await provider.snapshot(for: workout)
        _ = await provider.snapshot(for: workout)

        #expect(reads.withLock { $0 } == 1)
    }

    @Test func 前回の記録を読めなかったときは覚えずに次で読み直す() async throws {
        let (workout, previous) = try benchWorkout()
        let reads = Mutex(0)
        let provider = provider(active: { workout }, previous: { _ in
            let count = reads.withLock { $0 += 1; return $0 }
            if count == 1 { throw ReadError() }
            return previous
        })

        let failed = await provider.snapshot(for: workout)
        let retried = await provider.snapshot(for: workout)

        #expect(failed.session?.previousText == nil)
        #expect(retried.session?.previousText != nil)
        #expect(reads.withLock { $0 } == 2)
    }

    @Test func 別のトレーニングを始めたら前回の記録を読み直す() async throws {
        let (first, previous) = try benchWorkout()
        let (second, _) = try benchWorkout()
        let reads = Mutex(0)
        let provider = provider(active: { nil }, previous: { _ in
            reads.withLock { $0 += 1 }
            return previous
        })

        _ = await provider.snapshot(for: first)
        _ = await provider.snapshot(for: nil)
        _ = await provider.snapshot(for: second)

        #expect(reads.withLock { $0 } == 2)
    }

    @Test func 表示内容の問い合わせには今の表示内容で答える() async throws {
        let (workout, _) = try benchWorkout()

        let snapshot = await provider(active: { workout }).reply(to: .snapshot)

        #expect(snapshot?.session?.exerciseName == "ベンチプレス")
    }

    @Test func 読めない問い合わせには答えない() async throws {
        let (workout, _) = try benchWorkout()

        #expect(await provider(active: { workout }).reply(to: nil) == nil)
    }
}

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

        #expect(session.upcoming.first?.exercise.name == "ベンチプレス")
        #expect(session.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 57.5, reps: 10)))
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

        #expect(session.upcoming.first?.exercise.name == "ベンチプレス")
        #expect(session.upcoming.first?.previousText == nil)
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
        #expect(second.session?.upcoming.first?.previousText == first.session?.upcoming.first?.previousText)
        #expect(second.session?.upcoming.first?.previousText != nil)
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

        #expect(failed.session?.upcoming.first?.previousText == nil)
        #expect(retried.session?.upcoming.first?.previousText != nil)
        #expect(reads.withLock { $0 } == 2)
    }

    @Test func トレーニングを終えたら覚えた前回の記録を消す() async throws {
        let (workout, previous) = try benchWorkout()
        let reads = Mutex(0)
        let provider = provider(active: { nil }, previous: { _ in
            reads.withLock { $0 += 1 }
            return previous
        })

        _ = await provider.snapshot(for: workout)
        _ = await provider.snapshot(for: nil)
        _ = await provider.snapshot(for: workout)

        #expect(reads.withLock { $0 } == 2)
    }

    @Test func 終えずに別のトレーニングへ替わっても前回の記録を読み直す() async throws {
        let (first, previous) = try benchWorkout()
        let (second, _) = try benchWorkout()
        #expect(first.id != second.id)
        let reads = Mutex(0)
        let provider = provider(active: { nil }, previous: { _ in
            reads.withLock { $0 += 1 }
            return previous
        })

        _ = await provider.snapshot(for: first)
        _ = await provider.snapshot(for: second)

        #expect(reads.withLock { $0 } == 2)
    }

    @Test func 種目を切り替えたらその種目の前回の記録を読む() async throws {
        let lastBench = Workout.fixture(plan: [(.benchPress, [(60, 8)])], finished: true)
        let lastSquat = Workout.fixture(plan: [(.squat, [(100, 5)])], finished: true)
        let records = [
            Exercise.benchPress.id: try #require(PreviousRecord(workout: lastBench, exerciseID: Exercise.benchPress.id)),
            Exercise.squat.id: try #require(PreviousRecord(workout: lastSquat, exerciseID: Exercise.squat.id)),
        ]
        let requested = Mutex<[UUID]>([])
        let provider = provider(active: { nil }, previous: { exerciseID in
            requested.withLock { $0.append(exerciseID) }
            return records[exerciseID]
        })
        let bench = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 2), (.squat, 1)]),
            exercises: [.benchPress, .squat],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        let squat = try bench.applying(.selectExercise(workoutExerciseID: bench.exercises[1].id), at: date)
        let backToBench = try squat.applying(.selectExercise(workoutExerciseID: bench.exercises[0].id), at: date)

        _ = await provider.snapshot(for: bench)
        let squatSnapshot = await provider.snapshot(for: squat)
        let benchAgain = await provider.snapshot(for: backToBench)

        #expect(requested.withLock { $0 } == [Exercise.benchPress.id, Exercise.squat.id])
        #expect(squatSnapshot.session?.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 100, reps: 5)))
        #expect(benchAgain.session?.upcoming.first?.previousText == String(localized: SetMessages.previous(weightKg: 60, reps: 8)))
    }

    @Test func 今処理した命令の受領を最近の受領と重ねずに載せる() async throws {
        let (workout, _) = try benchWorkout()
        let (old, new) = (WatchReceipt(commandID: UUID(), failure: nil), WatchReceipt(commandID: UUID(), failure: "理由"))
        let provider = WatchSnapshotProvider(
            activeWorkout: { workout },
            previousRecord: { _ in nil },
            recentReceipts: { [old, new] },
            now: FixedClock.now
        )

        #expect(await provider.current(receipts: [new])?.receipts == [new, old])
        #expect(await provider.snapshot(for: nil).receipts == [old, new])
    }

    @Test func 後の種目は今の種目の後ろに並べて送る() async throws {
        let workout = Workout.start(
            routine: Routine.fixture(exercises: [(.benchPress, 2), (.squat, 1)]),
            exercises: [.benchPress, .squat],
            previousRecords: [:],
            languageCode: "ja",
            at: date
        )
        let squatFirst = try workout.applying(.selectExercise(workoutExerciseID: workout.exercises[1].id), at: date)

        let session = try #require(await provider(active: { squatFirst }).current()?.session)

        #expect(session.workoutID == workout.id)
        #expect(session.upcoming.map(\.exercise.name) == ["スクワット", "ベンチプレス", "ベンチプレス"])
    }
}

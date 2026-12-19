import Foundation
import Testing
@testable import Liftra

/// 回す順番の「次」を選び直す（Issue #121）。
struct RotationNextChoiceTests {
    private let upperA = Routine.fixture(name: "上半身A", sortOrder: 0)
    private let lower = Routine.fixture(name: "下半身", sortOrder: 1)
    private let upperB = Routine.fixture(name: "上半身B", sortOrder: 2)

    private var rotationIDs: [UUID] { [upperA.id, lower.id, upperB.id, lower.id] }

    private func workout(_ routine: Routine, startedAt: Date) -> Workout {
        var workout = Workout.fixture(startedAt: startedAt, finished: true)
        workout.routineID = routine.id
        workout.finishedAt = startedAt.addingTimeInterval(3_600)
        return workout
    }

    @Test func 選んだあとに記録が無ければ同じメニューが2回あっても選んだ行を返す() {
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [], chosenIndex: 3) == 3)
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [], chosenIndex: 1) == 1)
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [UUID()], chosenIndex: 3) == 3)
    }

    @Test func 選んだメニューを行うと選んだ行の次へ進む() {
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [lower.id], chosenIndex: 3) == 0)
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [lower.id], chosenIndex: 1) == 2)
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [upperA.id, lower.id], chosenIndex: 3) == 1)
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [lower.id, upperB.id, lower.id], chosenIndex: 1) == 0)
    }

    @Test func 同じ並びがくり返す順番でも選んだ行から数えて進む() {
        let upper = UUID(), lowerID = UUID()
        let repeating = [upper, lowerID, upper, lowerID]

        #expect(SplitRotation.nextIndex(in: repeating, historySinceChoice: [upper], chosenIndex: 2) == 3)
        #expect(SplitRotation.nextIndex(in: repeating, historySinceChoice: [lowerID, upper], chosenIndex: 2) == 0)
        #expect(SplitRotation.nextIndex(in: repeating, historySinceChoice: [upper], chosenIndex: 0) == 1)
    }

    @Test func 選んだ行と違うメニューを行ったら記録と照らし合わせて決める() {
        // 03 の上半身Bを選んだが、上半身Aを行った。上半身Aの次は 01 の下半身。
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [upperA.id], chosenIndex: 2) == 1)
    }

    @Test func 順番が1件だけや範囲外の位置でもおかしな位置を返さない() {
        let single = [upperA.id]
        #expect(SplitRotation.nextIndex(in: single, historySinceChoice: [], chosenIndex: 0) == 0)
        #expect(SplitRotation.nextIndex(in: single, historySinceChoice: [upperA.id], chosenIndex: 0) == 0)
        // 位置が順番の外なら、選んでいないときと同じ計算に戻す。
        #expect(SplitRotation.nextIndex(in: rotationIDs, historySinceChoice: [upperA.id], chosenIndex: 9) == 1)
        #expect(SplitRotation.nextIndex(in: [], historySinceChoice: [], chosenIndex: 0) == nil)
    }

    @Test func 選んだ次がホームの次になり選ぶ前の記録には引きずられない() async throws {
        let routines = InMemoryRoutineRepository(routines: [upperA, lower, upperB])
        try await SaveRotationUseCase(routines: routines).execute(rotationIDs)
        let chosenAt = FixedClock.date
        // 記録だけなら上半身A → 次は 01 の下半身。
        let workouts = InMemoryWorkoutRepository(workouts: [workout(upperA, startedAt: chosenAt.addingTimeInterval(-86_400))])
        let goals = InMemoryTrainingGoalRepository()
        try #require(try await GetSplitUseCase(routines: routines, workouts: workouts, goals: goals).execute().nextIndex == 1)

        await ChooseNextInRotationUseCase(goals: goals, now: { chosenAt }).execute(index: 3, in: rotationIDs)
        let split = try await GetSplitUseCase(routines: routines, workouts: workouts, goals: goals).execute()

        #expect(split.nextIndex == 3)
        #expect(split.next == lower)
    }

    @Test func 選んだあとに行った記録で選んだ行から順に進む() async throws {
        let routines = InMemoryRoutineRepository(routines: [upperA, lower, upperB])
        try await SaveRotationUseCase(routines: routines).execute(rotationIDs)
        let chosenAt = FixedClock.date
        let goals = InMemoryTrainingGoalRepository()
        await ChooseNextInRotationUseCase(goals: goals, now: { chosenAt }).execute(index: 3, in: rotationIDs)
        let workouts = InMemoryWorkoutRepository(workouts: [
            workout(upperA, startedAt: chosenAt.addingTimeInterval(-86_400)),
            workout(lower, startedAt: chosenAt.addingTimeInterval(3_600)),
        ])

        let split = try await GetSplitUseCase(routines: routines, workouts: workouts, goals: goals).execute()

        #expect(split.nextIndex == 0)
    }

    @Test func トレーニング中に選んだ次はそのトレーニングを終えても残る() async throws {
        let routines = InMemoryRoutineRepository(routines: [upperA, lower, upperB])
        try await SaveRotationUseCase(routines: routines).execute(rotationIDs)
        let chosenAt = FixedClock.date
        let goals = InMemoryTrainingGoalRepository()
        await ChooseNextInRotationUseCase(goals: goals, now: { chosenAt }).execute(index: 2, in: rotationIDs)
        // 選ぶ30分前に始め、選んだあとに終えた。同時刻に始めたものも選ぶ前の扱い。
        let workouts = InMemoryWorkoutRepository(workouts: [
            workout(upperA, startedAt: chosenAt.addingTimeInterval(-1_800)),
            workout(upperA, startedAt: chosenAt),
        ])

        let split = try await GetSplitUseCase(routines: routines, workouts: workouts, goals: goals).execute()

        #expect(split.nextIndex == 2)
    }

    @Test func 回す順番を変えたら選んだ次は使わず記録から決める() async throws {
        let routines = InMemoryRoutineRepository(routines: [upperA, lower, upperB])
        try await SaveRotationUseCase(routines: routines).execute(rotationIDs)
        let goals = InMemoryTrainingGoalRepository()
        await ChooseNextInRotationUseCase(goals: goals, now: { FixedClock.date }).execute(index: 3, in: rotationIDs)
        try await SaveRotationUseCase(routines: routines).execute([upperA.id, lower.id, upperB.id])
        let workouts = InMemoryWorkoutRepository(workouts: [workout(upperA, startedAt: FixedClock.date.addingTimeInterval(-60))])

        let split = try await GetSplitUseCase(routines: routines, workouts: workouts, goals: goals).execute()

        #expect(split.nextIndex == 1)
    }

    @Test func 順番の外の位置は保存しない() async {
        let goals = InMemoryTrainingGoalRepository()

        await ChooseNextInRotationUseCase(goals: goals).execute(index: 4, in: rotationIDs)
        await ChooseNextInRotationUseCase(goals: goals).execute(index: -1, in: rotationIDs)
        await ChooseNextInRotationUseCase(goals: goals).execute(index: 0, in: [])

        #expect(await goals.rotationNextChoice() == nil)
    }

    @Test func 選んだ次は開き直しても残る() async throws {
        let suiteName = "RotationNextChoiceTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let choice = RotationNextChoice(index: 3, rotation: rotationIDs, chosenAt: FixedClock.date)

        await UserDefaultsTrainingGoalRepository(suiteName: suiteName).saveRotationNextChoice(choice)

        #expect(await UserDefaultsTrainingGoalRepository(suiteName: suiteName).rotationNextChoice() == choice)
    }
}

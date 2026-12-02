import Testing
@testable import Liftra

struct LogCurrentExerciseSetUseCaseTests {
    @Test func 直前の種目で重量と回数だけを記録できる() async throws {
        let sets = InMemoryWorkoutSetRepository(sets: [.fixture(exercise: .squat, weightKg: 100, reps: 5)])
        let logSet = LogSetUseCase(
            sets: sets,
            exercises: InMemoryExerciseRepository(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            now: FixedClock.now
        )
        let useCase = LogCurrentExerciseSetUseCase(sets: sets, logSet: logSet)

        let logged = try await useCase.execute(weightKg: 105, reps: 3, source: .siri)

        #expect(logged.exerciseID == Exercise.squat.id)
        #expect(logged.weightKg == 105)
        #expect(logged.reps == 3)
    }

    @Test func 記録が無いと今の種目が決まらない() async {
        let sets = InMemoryWorkoutSetRepository()
        let logSet = LogSetUseCase(
            sets: sets,
            exercises: InMemoryExerciseRepository(exercises: [.benchPress]),
            languageCode: "ja"
        )
        let useCase = LogCurrentExerciseSetUseCase(sets: sets, logSet: logSet)

        await #expect(throws: WorkoutError.noPreviousSet) {
            try await useCase.execute(weightKg: 75, reps: 4, source: .siri)
        }
    }
}

struct RepeatLastSetUseCaseTests {
    @Test func 直前と同じ種目重量回数で新しいセットを記録する() async throws {
        let previous = WorkoutSet.fixture(weightKg: 80, reps: 6, source: .manual)
        let sets = InMemoryWorkoutSetRepository(sets: [previous])
        let useCase = RepeatLastSetUseCase(sets: sets, now: FixedClock.now)

        let repeated = try await useCase.execute(source: .siri)

        #expect(repeated.id != previous.id)
        #expect(repeated.exerciseID == previous.exerciseID)
        #expect(repeated.weightKg == 80)
        #expect(repeated.reps == 6)
        #expect(repeated.source == .siri)
        #expect(repeated.completedAt == FixedClock.date)
        #expect(await sets.sets.count == 2)
    }

    @Test func 記録が無いと繰り返せない() async {
        let useCase = RepeatLastSetUseCase(sets: InMemoryWorkoutSetRepository())

        await #expect(throws: WorkoutError.noPreviousSet) {
            try await useCase.execute(source: .siri)
        }
    }
}

struct UndoLastSetUseCaseTests {
    @Test func 直前のセットだけを取り消す() async throws {
        let first = WorkoutSet.fixture(reps: 1)
        let second = WorkoutSet.fixture(reps: 2)
        let sets = InMemoryWorkoutSetRepository(sets: [first, second])
        let useCase = UndoLastSetUseCase(sets: sets)

        let removed = try await useCase.execute()

        #expect(removed == second)
        #expect(await sets.sets == [first])
    }

    @Test func 記録が無いと取り消せない() async {
        let useCase = UndoLastSetUseCase(sets: InMemoryWorkoutSetRepository())

        await #expect(throws: WorkoutError.noPreviousSet) {
            try await useCase.execute()
        }
    }
}

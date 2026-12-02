import Foundation
import Testing
@testable import Liftra

struct LogSetUseCaseTests {
    private func makeSUT(
        exercises: [Exercise] = [.benchPress],
        languageCode: String = "ja"
    ) -> (LogSetUseCase, InMemoryWorkoutSetRepository) {
        let sets = InMemoryWorkoutSetRepository()
        let useCase = LogSetUseCase(
            sets: sets,
            exercises: InMemoryExerciseRepository(exercises: exercises),
            languageCode: languageCode,
            now: FixedClock.now
        )
        return (useCase, sets)
    }

    @Test func 種目と重量と回数を指定してセットを保存できる() async throws {
        let (useCase, sets) = makeSUT()

        let logged = try await useCase.execute(
            exerciseID: Exercise.benchPress.id,
            weightKg: 75,
            reps: 4,
            source: .siri
        )

        #expect(logged.exerciseName == "ベンチプレス")
        #expect(logged.weightKg == 75)
        #expect(logged.reps == 4)
        #expect(logged.source == .siri)
        #expect(logged.completedAt == FixedClock.date)
        #expect(await sets.sets == [logged])
    }

    @Test func 種目名は記録時点の言語で保存される() async throws {
        let (useCase, _) = makeSUT(languageCode: "en")

        let logged = try await useCase.execute(
            exerciseID: Exercise.benchPress.id,
            weightKg: 75,
            reps: 4,
            source: .manual
        )

        #expect(logged.exerciseName == "Barbell Bench Press")
    }

    @Test(arguments: [-0.5, 1000.5, Double.nan])
    func 範囲外の重量は保存しない(weight: Double) async {
        let (useCase, sets) = makeSUT()

        await #expect(throws: WorkoutError.invalidWeight) {
            try await useCase.execute(exerciseID: Exercise.benchPress.id, weightKg: weight, reps: 4, source: .siri)
        }
        #expect(await sets.sets.isEmpty)
    }

    @Test(arguments: [0.0, 1000.0])
    func 重量の境界値は保存できる(weight: Double) async throws {
        let (useCase, _) = makeSUT()

        let logged = try await useCase.execute(
            exerciseID: Exercise.benchPress.id,
            weightKg: weight,
            reps: 4,
            source: .siri
        )

        #expect(logged.weightKg == weight)
    }

    @Test(arguments: [0, 1000])
    func 範囲外の回数は保存しない(reps: Int) async {
        let (useCase, sets) = makeSUT()

        await #expect(throws: WorkoutError.invalidReps) {
            try await useCase.execute(exerciseID: Exercise.benchPress.id, weightKg: 75, reps: reps, source: .siri)
        }
        #expect(await sets.sets.isEmpty)
    }

    @Test func 存在しない種目は保存しない() async {
        let (useCase, sets) = makeSUT()

        await #expect(throws: WorkoutError.exerciseNotFound) {
            try await useCase.execute(exerciseID: UUID(), weightKg: 75, reps: 4, source: .siri)
        }
        #expect(await sets.sets.isEmpty)
    }
}

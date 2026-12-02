import Testing
@testable import Liftra

// Fake が本物と違う振る舞いをすると、それを使う全テストが嘘になるため Fake 自体も検証する。
struct InMemoryWorkoutSetRepositoryTests {
    @Test func 最後に保存したセットが最新になる() async {
        let repository = InMemoryWorkoutSetRepository()
        let first = WorkoutSet.fixture(reps: 1)
        let second = WorkoutSet.fixture(reps: 2)

        await repository.save(first)
        await repository.save(second)

        #expect(await repository.latest() == second)
        #expect(await repository.recent(limit: 10) == [second, first])
    }

    @Test func 最新を削除すると一つ前が最新になる() async {
        let first = WorkoutSet.fixture(reps: 1)
        let second = WorkoutSet.fixture(reps: 2)
        let repository = InMemoryWorkoutSetRepository(sets: [first, second])

        let removed = await repository.deleteLatest()

        #expect(removed == second)
        #expect(await repository.latest() == first)
    }
}

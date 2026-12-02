@testable import Liftra

actor InMemoryWorkoutSetRepository: WorkoutSetRepository {
    private(set) var sets: [WorkoutSet]

    init(sets: [WorkoutSet] = []) {
        self.sets = sets
    }

    func save(_ set: WorkoutSet) {
        sets.append(set)
    }

    func latest() -> WorkoutSet? {
        sets.last
    }

    func recent(limit: Int) -> [WorkoutSet] {
        Array(sets.reversed().prefix(limit))
    }

    func deleteLatest() -> WorkoutSet? {
        sets.popLast()
    }
}

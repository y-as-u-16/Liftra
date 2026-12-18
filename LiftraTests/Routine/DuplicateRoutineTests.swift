import Foundation
import Testing
@testable import Liftra

struct DuplicateRoutineTests {
    @Test func 複製は新しいメニューと同じく最後に同じ種目で入り元とは別のメニューになる() async throws {
        let chest = Routine.fixture(name: "胸の日", exercises: [(.benchPress, 3), (.squat, 4)], sortOrder: 0)
        let legs = Routine.fixture(name: "脚の日", muscles: [.quadriceps], sortOrder: 1)
        let repository = InMemoryRoutineRepository(routines: [chest, legs])

        let copy = try await DuplicateRoutineUseCase(routines: repository).execute(chest, copyLabel: "コピー")

        let saved = try await repository.all()
        #expect(saved.map(\.name) == ["胸の日", "脚の日", "胸の日 コピー"])
        #expect(copy.id != chest.id)
        #expect(copy.targetMuscles == chest.targetMuscles)
        #expect(copy.exercises.map(\.exerciseID) == chest.exercises.map(\.exerciseID))
        #expect(copy.exercises.map(\.setCount) == [3, 4])
        #expect(Set(copy.exercises.map(\.id)).isDisjoint(with: chest.exercises.map(\.id)))
        #expect(try await repository.find(id: chest.id) == chest)
    }

    @Test func 回す順番を決めてあれば新しいメニューと同じく複製は順番の最後に入る() async throws {
        let chest = Routine.fixture(name: "胸の日", sortOrder: 0)
        let legs = Routine.fixture(name: "脚の日", sortOrder: 1)
        let repository = InMemoryRoutineRepository(routines: [chest, legs], rotation: [legs.id, chest.id])

        let copy = try await DuplicateRoutineUseCase(routines: repository).execute(chest, copyLabel: "コピー")

        #expect(try await repository.rotation() == [legs.id, chest.id, copy.id])
    }

    @Test func 同じ名前の複製があれば番号を付ける() {
        let taken: Set<String> = ["胸の日", "胸の日 コピー", "胸の日 コピー 2"]

        let name = Routine.copyName(of: "胸の日", label: "コピー", taken: taken)

        #expect(name == "胸の日 コピー 3")
    }

    @Test func 長い名前は上限に収まるよう元の名前を詰める() throws {
        let long = String(repeating: "あ", count: Routine.maxNameLength)

        let name = Routine.copyName(of: long, label: "Copy", taken: [long, "\(long.prefix(25)) Copy"])

        #expect(name == String(repeating: "あ", count: 23) + " Copy 2")
        #expect(try Routine.fixture(name: name).validated().name == name)
    }

    @Test func 詰めた所が空白なら空白を残さない() {
        let name = Routine.copyName(of: String(repeating: "a", count: 24) + "  end", label: "Copy", taken: [])

        #expect(name == String(repeating: "a", count: 24) + " Copy")
    }

    @Test func 空いている番号があれば若い番号を使う() {
        #expect(Routine.copyName(of: "胸", label: "コピー", taken: ["胸 コピー 2"]) == "胸 コピー")
    }

    @Test func 複製は重量や回数や休憩の目標と種目の順番も引き継ぐ() {
        let planned = RoutineExercise(
            id: UUID(), exerciseID: Exercise.benchPress.id, setCount: 4,
            targetWeightKg: 60, targetReps: 8, restSeconds: 90, sortOrder: 0
        )
        let second = RoutineExercise(
            id: UUID(), exerciseID: Exercise.squat.id, setCount: 2,
            targetWeightKg: nil, targetReps: nil, restSeconds: nil, sortOrder: 1
        )
        let original = Routine(id: UUID(), name: "胸", targetMuscles: [.chest], exercises: [planned, second], sortOrder: 0)

        let copy = original.duplicated(named: "胸 コピー")

        #expect(copy.exercises.count == original.exercises.count)
        for (copied, source) in zip(copy.exercises, original.exercises) {
            let sameButID = RoutineExercise(
                id: copied.id, exerciseID: source.exerciseID, setCount: source.setCount,
                targetWeightKg: source.targetWeightKg, targetReps: source.targetReps,
                restSeconds: source.restSeconds, sortOrder: source.sortOrder
            )
            #expect(copied == sameButID)
        }
    }

    @Test func 一覧に無いメニューは複製できない() async throws {
        let repository = InMemoryRoutineRepository(routines: [.fixture(name: "胸")])

        await #expect(throws: RoutineError.routineNotFound) {
            _ = try await DuplicateRoutineUseCase(routines: repository).execute(.fixture(name: "消えた"), copyLabel: "コピー")
        }
    }
}

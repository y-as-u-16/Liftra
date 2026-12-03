import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class SplitViewModel {
    private(set) var split: Split = .empty
    private(set) var catalog: [Exercise] = []
    var errorMessage: LocalizedStringResource?

    var routines: [Routine] { split.routines }

    private let dependencies: AppDependencies
    let languageCode: String

    init(dependencies: AppDependencies, languageCode: String = AppLanguage.currentCode) {
        self.dependencies = dependencies
        self.languageCode = languageCode
    }

    func load() async {
        await perform {
            split = try await dependencies.getSplit.execute()
            catalog = try await dependencies.getExercises.all()
        }
    }

    func apply(_ template: SplitTemplate) async {
        await perform {
            if catalog.isEmpty { catalog = try await dependencies.getExercises.all() }
            _ = try await dependencies.applySplitTemplate.execute(template.routines(using: catalog))
            split = try await dependencies.getSplit.execute()
        }
    }

    func delete(at offsets: IndexSet) async {
        let ids = offsets.map { routines[$0].id }
        await perform {
            for id in ids {
                try await dependencies.deleteRoutine.execute(id: id)
            }
            split = try await dependencies.getSplit.execute()
        }
    }

    func move(from source: IndexSet, to destination: Int) async {
        var reordered = routines
        reordered.move(fromOffsets: source, toOffset: destination)
        await perform {
            try await dependencies.reorderRoutines.execute(ids: reordered.map(\.id))
            split = try await dependencies.getSplit.execute()
        }
    }

    func addToRotation(_ routine: Routine) async {
        await saveRotation(split.rotation + [routine])
    }

    func removeFromRotation(at offsets: IndexSet) async {
        var remaining = split.rotation
        remaining.remove(atOffsets: offsets)
        // 空にすると「メニューの並び順」に戻ってしまい、消したはずの日が全部戻って見える。
        guard !remaining.isEmpty else { return }
        await saveRotation(remaining)
    }

    func moveRotation(from source: IndexSet, to destination: Int) async {
        var reordered = split.rotation
        reordered.move(fromOffsets: source, toOffset: destination)
        // List の並べ替えは手を離した直後に反映しないと、一瞬元の位置に戻って見える。
        split = Split(routines: split.routines, rotation: reordered, nextIndex: split.nextIndex)
        await saveRotation(reordered)
    }

    private func saveRotation(_ rotation: [Routine]) async {
        await perform {
            try await dependencies.saveRotation.execute(rotation.map(\.id))
            split = try await dependencies.getSplit.execute()
        }
    }

    func makeEditor(for routine: Routine?) -> RoutineEditorViewModel {
        RoutineEditorViewModel(
            routine: routine ?? Routine(id: UUID(), name: "", targetMuscles: [], exercises: [], sortOrder: routines.count),
            catalog: catalog,
            dependencies: dependencies,
            languageCode: languageCode
        )
    }

    private func perform(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

@MainActor
@Observable
final class RoutineEditorViewModel: Identifiable {
    let id = UUID()
    var draft: Routine
    var searchText = ""
    var showsAllExercises = false
    private(set) var isSaved = false
    var errorMessage: LocalizedStringResource?

    let catalog: [Exercise]
    private let dependencies: AppDependencies
    private let languageCode: String

    init(routine: Routine, catalog: [Exercise], dependencies: AppDependencies, languageCode: String) {
        draft = routine
        self.catalog = catalog
        self.dependencies = dependencies
        self.languageCode = languageCode
    }

    func displayName(of exercise: Exercise) -> String {
        exercise.displayName(languageCode: languageCode)
    }

    func exercise(for planned: RoutineExercise) -> Exercise? {
        catalog.first { $0.id == planned.exerciseID }
    }

    func toggle(_ muscle: MuscleGroup) {
        if draft.targetMuscles.contains(muscle) {
            draft.targetMuscles.removeAll { $0 == muscle }
        } else {
            draft.targetMuscles.append(muscle)
        }
    }

    /// 対象部位で絞った種目の候補。部位を選んでいない、または「すべて表示」なら全種目。
    var candidates: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pool = query.isEmpty ? catalog : ExerciseMatcher.search(catalog, query: query)
        guard !showsAllExercises, !draft.targetMuscles.isEmpty, query.isEmpty else { return pool }
        return pool.filter { exercise in
            draft.targetMuscles.contains(exercise.muscleGroup)
                || !Set(exercise.secondaryMuscles).isDisjoint(with: draft.targetMuscles)
        }
    }

    func add(_ exercise: Exercise) {
        guard !draft.exercises.contains(where: { $0.exerciseID == exercise.id }) else { return }
        draft.exercises.append(
            RoutineExercise(
                id: UUID(),
                exerciseID: exercise.id,
                setCount: 3,
                targetWeightKg: nil,
                targetReps: nil,
                restSeconds: nil,
                sortOrder: draft.exercises.count
            )
        )
        searchText = ""
    }

    func removeExercises(at offsets: IndexSet) {
        draft.exercises.remove(atOffsets: offsets)
    }

    func moveExercises(from source: IndexSet, to destination: Int) {
        draft.exercises.move(fromOffsets: source, toOffset: destination)
    }

    func save() async {
        do {
            draft = try await dependencies.saveRoutine.execute(draft)
            isSaved = true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

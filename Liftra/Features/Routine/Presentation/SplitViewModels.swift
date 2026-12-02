import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class SplitViewModel {
    private(set) var routines: [Routine] = []
    private(set) var catalog: [Exercise] = []
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies
    let languageCode: String

    init(dependencies: AppDependencies, languageCode: String = AppLanguage.currentCode) {
        self.dependencies = dependencies
        self.languageCode = languageCode
    }

    func load() async {
        await perform {
            routines = try await dependencies.getRoutines.execute()
            catalog = try await dependencies.getExercises.all()
        }
    }

    func apply(_ template: SplitTemplate) async {
        await perform {
            if catalog.isEmpty { catalog = try await dependencies.getExercises.all() }
            routines = try await dependencies.applySplitTemplate.execute(template.routines(using: catalog))
        }
    }

    func delete(at offsets: IndexSet) async {
        let ids = offsets.map { routines[$0].id }
        await perform {
            for id in ids {
                try await dependencies.deleteRoutine.execute(id: id)
            }
            routines = try await dependencies.getRoutines.execute()
        }
    }

    func move(from source: IndexSet, to destination: Int) async {
        var reordered = routines
        reordered.move(fromOffsets: source, toOffset: destination)
        routines = reordered
        await perform {
            try await dependencies.reorderRoutines.execute(ids: reordered.map(\.id))
            routines = try await dependencies.getRoutines.execute()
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

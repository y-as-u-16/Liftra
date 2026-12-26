import Foundation
import SwiftData

@ModelActor
actor SwiftDataRoutineRepository: RoutineRepository {
    func all() throws -> [Routine] {
        try fetchAll().map(RoutineMapper.domain(from:))
    }

    func find(id: UUID) throws -> Routine? {
        try fetch(id: id).map(RoutineMapper.domain(from:))
    }

    func save(_ routine: Routine) throws {
        if let existing = try fetch(id: routine.id) {
            // 並び順は reorder でだけ変える。編集画面からの保存で順番が崩れないように。
            var keepingOrder = routine
            keepingOrder.sortOrder = existing.sortOrder
            RoutineMapper.apply(keepingOrder, to: existing, in: modelContext)
        } else {
            var appended = routine
            appended.sortOrder = (try fetchAll().map(\.sortOrder).max() ?? -1) + 1
            RoutineMapper.insert(appended, into: modelContext)
            // 順番を決めてあるときだけ末尾に足す。決めていなければメニューの並びがそのまま順番になる。
            let slots = try fetchSlots()
            if !slots.isEmpty {
                modelContext.insert(SplitSlotModel(id: UUID(), routineID: routine.id, sortOrder: slots.count))
            }
        }
        try modelContext.saveOrRollback()
    }

    func update(id: UUID, _ transform: @Sendable (Routine) throws -> Routine) throws {
        guard let routine = try find(id: id) else { throw RoutineError.routineNotFound }
        let updated = try transform(routine)
        guard updated != routine else { return }
        try save(updated)
    }

    func delete(id: UUID) throws {
        guard let model = try fetch(id: id) else { return }
        modelContext.delete(model)
        let remaining = try fetchSlots().filter { slot in
            guard slot.routineID == id else { return true }
            modelContext.delete(slot)
            return false
        }
        for (index, slot) in remaining.enumerated() {
            slot.sortOrder = index
        }
        try modelContext.saveOrRollback()
    }

    func rotation() throws -> [UUID] {
        let slots = try fetchSlots()
        return slots.isEmpty ? try fetchAll().map(\.id) : slots.map(\.routineID)
    }

    func saveRotation(_ routineIDs: [UUID]) throws {
        try replaceSlots(with: routineIDs)
        try modelContext.saveOrRollback()
    }

    func reorder(ids: [UUID]) throws {
        let models = try fetchAll()
        for (index, id) in ids.enumerated() {
            models.first { $0.id == id }?.sortOrder = index
        }
        try modelContext.saveOrRollback()
    }

    func replaceAll(with routines: [Routine]) throws {
        for model in try fetchAll() {
            modelContext.delete(model)
        }
        for routine in routines {
            RoutineMapper.insert(routine, into: modelContext)
        }
        try replaceSlots(with: [])
        try modelContext.saveOrRollback()
    }

    private func replaceSlots(with routineIDs: [UUID]) throws {
        for slot in try fetchSlots() {
            modelContext.delete(slot)
        }
        for (index, routineID) in routineIDs.enumerated() {
            modelContext.insert(SplitSlotModel(id: UUID(), routineID: routineID, sortOrder: index))
        }
    }

    private func fetchSlots() throws -> [SplitSlotModel] {
        try modelContext.fetch(FetchDescriptor<SplitSlotModel>(sortBy: [SortDescriptor(\.sortOrder)]))
    }

    private func fetchAll() throws -> [RoutineModel] {
        try modelContext.fetch(FetchDescriptor<RoutineModel>(sortBy: [SortDescriptor(\.sortOrder)]))
    }

    private func fetch(id: UUID) throws -> RoutineModel? {
        var descriptor = FetchDescriptor<RoutineModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}

enum RoutineMapper {
    static func insert(_ routine: Routine, into context: ModelContext) {
        let model = RoutineModel(id: routine.id)
        context.insert(model)
        apply(routine, to: model, in: context)
    }

    /// 種目は数が少なく並べ替えも多いので、ID で突き合わせず作り直す。
    static func apply(_ routine: Routine, to model: RoutineModel, in context: ModelContext) {
        model.name = routine.name
        model.targetMusclesRaw = routine.targetMuscles.map(\.rawValue)
        model.sortOrder = routine.sortOrder
        model.updatedAt = Date()
        for exercise in model.exercises ?? [] {
            context.delete(exercise)
        }
        model.exercises = routine.exercises.map { exercise in
            let child = RoutineExerciseModel(id: exercise.id)
            context.insert(child)
            child.exerciseID = exercise.exerciseID
            child.setCount = exercise.setCount
            child.targetWeightKg = exercise.targetWeightKg
            child.targetReps = exercise.targetReps
            child.restSeconds = exercise.restSeconds
            child.sortOrder = exercise.sortOrder
            return child
        }
    }

    static func domain(from model: RoutineModel) -> Routine {
        Routine(
            id: model.id,
            name: model.name,
            targetMuscles: model.targetMusclesRaw.compactMap(MuscleGroup.init(rawValue:)),
            exercises: (model.exercises ?? []).sorted { $0.sortOrder < $1.sortOrder }.map { child in
                RoutineExercise(
                    id: child.id,
                    exerciseID: child.exerciseID,
                    setCount: child.setCount,
                    targetWeightKg: child.targetWeightKg,
                    targetReps: child.targetReps,
                    restSeconds: child.restSeconds,
                    sortOrder: child.sortOrder
                )
            },
            sortOrder: model.sortOrder
        )
    }
}

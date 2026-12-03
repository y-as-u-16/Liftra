import Foundation
import SwiftData

// 設計書 7.2。CloudKit 同期に備え、unique 制約を付けず全項目に既定値を置く（ARCHITECTURE.md #8）。
@Model
final class ExerciseModel {
    var id: UUID = UUID()
    var masterKey: String?
    var names: [String: String] = [:]
    var aliases: [String] = []
    var muscleGroupRaw: String = MuscleGroup.other.rawValue
    var secondaryMusclesRaw: [String] = []
    var equipmentRaw: String = Equipment.other.rawValue
    var trackingTypeRaw: String = TrackingType.weightAndReps.rawValue
    var defaultRestSeconds: Int?
    var isCustom: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(exercise: Exercise, now: Date) {
        id = exercise.id
        masterKey = exercise.masterKey
        names = exercise.names
        aliases = exercise.aliases
        apply(muscles: exercise)
        equipmentRaw = exercise.equipment.rawValue
        trackingTypeRaw = exercise.trackingType.rawValue
        defaultRestSeconds = exercise.defaultRestSeconds
        isCustom = exercise.isCustom
        createdAt = now
        updatedAt = now
    }

    /// スキーマを変えずに細かい部位を持つため、muscleGroupRaw には主働筋の名前を入れる。全身・その他だけは部位名のまま。
    func apply(muscles exercise: Exercise) {
        muscleGroupRaw = exercise.primaryMuscle?.rawValue ?? exercise.muscleGroup.rawValue
        secondaryMusclesRaw = exercise.secondaryMuscles.map(\.rawValue)
    }

    var domain: Exercise {
        let primary = Muscle(storedValue: muscleGroupRaw)
        return Exercise(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: primary?.group ?? MuscleGroup(rawValue: muscleGroupRaw) ?? .other,
            primaryMuscle: primary,
            secondaryMuscles: secondaryMusclesRaw.compactMap(Muscle.init(storedValue:)),
            equipment: Equipment(rawValue: equipmentRaw) ?? .other,
            trackingType: TrackingType(rawValue: trackingTypeRaw) ?? .weightAndReps,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        )
    }
}

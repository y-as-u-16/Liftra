import Foundation
import SwiftData

// 設計書 7.2。CloudKit 同期に備え、unique 制約を付けず全項目に既定値を置く（ARCHITECTURE.md #8）。
// 項目を変えたら LiftraSchema に版を足し、前の版の形を凍結コピーとして残す。
@Model
final class ExerciseModel {
    var id: UUID = UUID()
    var masterKey: String?
    var names: [String: String] = [:]
    var aliases: [String] = []
    var muscleGroupRaw: String = MuscleGroup.other.rawValue
    var secondaryMusclesRaw: [String] = []
    /// "upperChest:high" の形（Issue #75）。既存の行は V4 への移行で埋める。
    /// 筋肉を選ばなかった種目は空のままで、そのときは muscleGroupRaw から部位を読む。
    var muscleTargetsRaw: [String] = []
    /// 利用者が部位を変えた標準種目は、起動時に同梱データの部位で上書きしない（Issue #74）。
    var hasCustomMuscles: Bool = false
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

    /// 古い項目にも書いておき、効き具合が空の行でも部位が読めるようにする。
    func apply(muscles exercise: Exercise) {
        muscleGroupRaw = exercise.primaryMuscle?.rawValue ?? exercise.muscleGroup.rawValue
        secondaryMusclesRaw = exercise.secondaryMuscles.map(\.rawValue)
        muscleTargetsRaw = exercise.muscleTargets.map(MuscleTargetCoding.encode)
    }

    var domain: Exercise {
        let targets = muscleTargetsRaw.compactMap(MuscleTargetCoding.decode)
        let equipment = Equipment(rawValue: equipmentRaw) ?? .other
        let trackingType = TrackingType(rawValue: trackingTypeRaw) ?? .weightAndReps
        guard targets.isEmpty else {
            return Exercise(
                id: id,
                masterKey: masterKey,
                names: names,
                aliases: aliases,
                muscleTargets: targets,
                equipment: equipment,
                trackingType: trackingType,
                defaultRestSeconds: defaultRestSeconds,
                isCustom: isCustom
            )
        }
        let primary = Muscle(storedValue: muscleGroupRaw)
        return Exercise(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: primary?.group ?? MuscleGroup(rawValue: muscleGroupRaw) ?? .other,
            primaryMuscle: primary,
            secondaryMuscles: secondaryMusclesRaw.compactMap(Muscle.init(storedValue:)),
            equipment: equipment,
            trackingType: trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        )
    }
}

enum MuscleTargetCoding {
    private static let separator: Character = ":"

    static func encode(_ target: MuscleTarget) -> String {
        "\(target.muscle.rawValue)\(separator)\(target.emphasis.rawValue)"
    }

    static func decode(_ raw: String) -> MuscleTarget? {
        let parts = raw.split(separator: separator)
        guard parts.count == 2,
              let muscle = Muscle(rawValue: String(parts[0])),
              let emphasis = MuscleEmphasis(rawValue: String(parts[1])) else { return nil }
        return MuscleTarget(muscle: muscle, emphasis: emphasis)
    }
}

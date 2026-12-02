import Foundation

struct Exercise: Identifiable, Equatable, Sendable {
    static let fallbackLanguageCode = "en"

    let id: UUID
    let masterKey: String?
    let names: [String: String]
    let aliases: [String]
    let muscleGroup: MuscleGroup
    let secondaryMuscles: [MuscleGroup]
    let equipment: Equipment
    let trackingType: TrackingType
    let defaultRestSeconds: Int?
    let isCustom: Bool

    init(
        id: UUID,
        masterKey: String?,
        names: [String: String],
        aliases: [String],
        muscleGroup: MuscleGroup = .other,
        secondaryMuscles: [MuscleGroup] = [],
        equipment: Equipment = .other,
        trackingType: TrackingType = .weightAndReps,
        defaultRestSeconds: Int? = nil,
        isCustom: Bool
    ) {
        self.id = id
        self.masterKey = masterKey
        self.names = names
        self.aliases = aliases
        self.muscleGroup = muscleGroup
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.trackingType = trackingType
        self.defaultRestSeconds = defaultRestSeconds
        self.isCustom = isCustom
    }

    func displayName(languageCode: String?) -> String {
        if let languageCode, let name = names[languageCode] {
            return name
        }
        return names[Self.fallbackLanguageCode] ?? names.values.sorted().first ?? ""
    }

    var searchTerms: [String] {
        Array(names.values) + aliases
    }
}

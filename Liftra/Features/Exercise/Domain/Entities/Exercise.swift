import Foundation

struct Exercise: Identifiable, Equatable, Sendable {
    static let fallbackLanguageCode = "en"

    let id: UUID
    let masterKey: String?
    let names: [String: String]
    let aliases: [String]
    let muscleGroup: MuscleGroup
    /// 筋肉マップで数える筋肉。全身・その他の種目は nil。
    let primaryMuscle: Muscle?
    let secondaryMuscles: [Muscle]
    let equipment: Equipment
    let trackingType: TrackingType
    let defaultRestSeconds: Int?
    let isCustom: Bool
    /// シートの高さやグリップ幅など、種目ごとに覚えておくこと（Issue #46）。
    private(set) var note: String?

    static let maxNoteLength = 200

    /// primaryMuscle を省くと部位の代表の筋肉になる。
    init(
        id: UUID,
        masterKey: String?,
        names: [String: String],
        aliases: [String],
        muscleGroup: MuscleGroup = .other,
        primaryMuscle: Muscle? = nil,
        secondaryMuscles: [Muscle] = [],
        equipment: Equipment = .other,
        trackingType: TrackingType = .weightAndReps,
        defaultRestSeconds: Int? = nil,
        isCustom: Bool
    ) {
        self.id = id
        self.masterKey = masterKey
        self.names = names
        self.aliases = aliases
        let primary = primaryMuscle ?? muscleGroup.representativeMuscle
        self.muscleGroup = primary?.group ?? muscleGroup
        self.primaryMuscle = primary
        self.secondaryMuscles = secondaryMuscles.filter { $0 != primary }
        self.equipment = equipment
        self.trackingType = trackingType
        self.defaultRestSeconds = defaultRestSeconds
        self.isCustom = isCustom
    }

    func with(note: String?) -> Exercise {
        var copy = self
        copy.note = note
        return copy
    }

    func displayName(languageCode: String?) -> String {
        if let languageCode, let name = names[languageCode] {
            return name
        }
        return names[Self.fallbackLanguageCode] ?? names.values.sorted().first ?? ""
    }

    /// 種目を部位で探すときの当たり判定。補助筋で鍛える部位も含める。
    var trainedGroups: Set<MuscleGroup> {
        Set([muscleGroup] + secondaryMuscles.map(\.group))
    }

    var searchTerms: [String] {
        Array(names.values) + aliases
    }
}

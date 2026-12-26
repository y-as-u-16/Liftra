import Foundation

struct Exercise: Identifiable, Equatable, Sendable {
    static let fallbackLanguageCode = "en"

    let id: UUID
    let masterKey: String?
    let names: [String: String]
    let aliases: [String]
    let muscleGroup: MuscleGroup
    /// 効く筋肉と効き具合。強い順に並ぶ。全身・その他の種目は空。
    let muscleTargets: [MuscleTarget]
    let equipment: Equipment
    let trackingType: TrackingType
    let defaultRestSeconds: Int?
    let isCustom: Bool
    /// シートの高さやグリップ幅など、種目ごとに覚えておくこと（Issue #46）。
    private(set) var note: String?

    static let maxNoteLength = 200

    /// 種目をまとめて連結したメモは上限を超える（Issue #148）。開いたり直したりしただけで後ろを失わないよう、元の長さまでは許す。
    static func noteLimit(replacing existing: String?) -> Int {
        max(maxNoteLength, existing?.count ?? 0)
    }

    /// 前後の空白は落とし、長すぎる分は切り詰める。空なら nil。
    static func normalizedNote(_ text: String, replacing existing: String? = nil) -> String? {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(noteLimit(replacing: existing)))
        return trimmed.isEmpty ? nil : trimmed
    }

    /// muscleGroup は筋肉を1つも選ばなかったときだけ使う。選んだときは一番効く筋肉の部位になる。
    init(
        id: UUID,
        masterKey: String?,
        names: [String: String],
        aliases: [String],
        muscleGroup: MuscleGroup = .other,
        muscleTargets: [MuscleTarget],
        equipment: Equipment = .other,
        trackingType: TrackingType = .weightAndReps,
        defaultRestSeconds: Int? = nil,
        isCustom: Bool
    ) {
        self.id = id
        self.masterKey = masterKey
        self.names = names
        self.aliases = aliases
        let targets = MuscleTarget.normalized(muscleTargets)
        self.muscleTargets = targets
        self.muscleGroup = targets.first?.muscle.group ?? muscleGroup
        self.equipment = equipment
        self.trackingType = trackingType
        self.defaultRestSeconds = defaultRestSeconds
        self.isCustom = isCustom
    }

    /// 効き具合を持つ前の形。主働筋は「多め」、補助筋は「少なめ」として読む。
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
        let primary = primaryMuscle ?? muscleGroup.representativeMuscle
        let targets = (primary.map { [MuscleTarget(muscle: $0, emphasis: .high)] } ?? [])
            + secondaryMuscles.map { MuscleTarget(muscle: $0, emphasis: .low) }
        self.init(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: muscleGroup,
            muscleTargets: targets,
            equipment: equipment,
            trackingType: trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        )
    }

    func with(note: String?) -> Exercise {
        var copy = self
        copy.note = note
        return copy
    }

    func with(muscleTargets: [MuscleTarget]) -> Exercise {
        Exercise(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: muscleTargets.isEmpty && muscleGroup.representativeMuscle != nil ? .other : muscleGroup,
            muscleTargets: muscleTargets,
            equipment: equipment,
            trackingType: trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        ).with(note: note)
    }

    func with(trackingType: TrackingType) -> Exercise {
        Exercise(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: muscleGroup,
            muscleTargets: muscleTargets,
            equipment: equipment,
            trackingType: trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        ).with(note: note)
    }

    /// 同じ名前で登録し直されたときに戻す姿（Issue #73）。過去の記録とつながるよう ID は変えない。
    /// 自作の種目は、今回の名前と、選んだ部位・記録方式（#111）があればそれに合わせる。標準の種目はそのまま戻す。
    /// 筋肉を選ばず部位だけ選んだときは、同じ部位なら元の細かい筋肉を代表の筋肉で潰さない。
    func restored(as requested: Exercise, musclesWereChosen: Bool, trackingTypeWasChosen: Bool) -> Exercise {
        guard isCustom else { return self }
        let keepsMuscles = !musclesWereChosen && requested.muscleGroup == muscleGroup
        let muscles = keepsMuscles ? [] : requested.muscleTargets
        let followsRequestedTracking = trackingTypeWasChosen
            && trackingType.isSwitchable && requested.trackingType.isSwitchable
        let renamed = Exercise(
            id: id,
            masterKey: masterKey,
            names: names.merging(requested.names) { _, new in new },
            aliases: aliases,
            muscleGroup: muscleGroup,
            muscleTargets: muscleTargets,
            equipment: equipment,
            trackingType: followsRequestedTracking ? requested.trackingType : trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        ).with(note: note)
        return muscles.isEmpty ? renamed : renamed.with(muscleTargets: muscles)
    }

    func displayName(languageCode: String?) -> String {
        if let languageCode, let name = names[languageCode] {
            return name
        }
        return names[Self.fallbackLanguageCode] ?? names.values.sorted().first ?? ""
    }

    /// 一覧で部位として見せる、一番効く筋肉。
    var primaryMuscle: Muscle? {
        muscleTargets.first?.muscle
    }

    /// 一覧に出す部位。主働筋の属する大まかな部位で、どの画面でも同じ言葉にする（Issue #80）。
    var mainGroup: MuscleGroup {
        primaryMuscle?.group ?? muscleGroup
    }

    var secondaryMuscles: [Muscle] {
        muscleTargets.dropFirst().map(\.muscle)
    }

    /// 筋肉マップで1セットを各筋肉の何セット分と数えるか。
    var muscleWeights: [Muscle: Double] {
        Dictionary(muscleTargets.map { ($0.muscle, $0.emphasis.weight) }, uniquingKeysWith: max)
    }

    /// 部位の集計の重み。同じ部位の筋肉は一番強いものだけ使い、1セットを1セットより多く数えない。
    var groupWeights: [MuscleGroup: Double] {
        guard !muscleTargets.isEmpty else { return [muscleGroup: 1] }
        return Dictionary(muscleTargets.map { ($0.muscle.group, $0.emphasis.weight) }, uniquingKeysWith: max)
    }

    /// 種目を部位で探すときの当たり判定。少しだけ効く部位も含める。
    var trainedGroups: Set<MuscleGroup> {
        Set([muscleGroup] + muscleTargets.map(\.muscle.group))
    }

    var searchTerms: [String] {
        Array(names.values) + aliases
    }
}

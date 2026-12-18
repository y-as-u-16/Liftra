/// 筋肉マップと種目の対象に使う細かい部位。並びは図と一覧の表示順。
enum Muscle: String, Codable, CaseIterable, Sendable {
    case upperChest
    case midChest
    case lowerChest
    case traps
    case lats
    case lowerBack
    case frontDelts
    case sideDelts
    case rearDelts
    case biceps
    case triceps
    case forearms
    case abs
    case obliques
    case quadriceps
    case hamstrings
    case glutes
    case adductors
    case calves

    var group: MuscleGroup {
        switch self {
        case .upperChest, .midChest, .lowerChest: .chest
        case .traps, .lats, .lowerBack: .back
        case .frontDelts, .sideDelts, .rearDelts: .shoulders
        case .biceps: .biceps
        case .triceps: .triceps
        case .forearms: .forearms
        case .abs, .obliques: .core
        case .quadriceps: .quadriceps
        case .hamstrings: .hamstrings
        case .glutes: .glutes
        case .adductors: .adductors
        case .calves: .calves
        }
    }

    /// 保存値は細かい部位の名前。部位を細かく分ける前に保存した大まかな部位名は、代表の筋肉として読む。
    init?(storedValue: String) {
        if let muscle = Muscle(rawValue: storedValue) {
            self = muscle
        } else if let group = MuscleGroup(rawValue: storedValue), let muscle = group.representativeMuscle {
            self = muscle
        } else {
            return nil
        }
    }
}

enum BodyRegion: CaseIterable, Sendable {
    case upper
    case lower
}

extension MuscleGroup {
    /// 上半身の日・下半身の日に分ける組み方に合わせ、体幹は上半身に入れる（Issue #107）。
    var bodyRegion: BodyRegion? {
        switch self {
        case .chest, .back, .shoulders, .biceps, .triceps, .forearms, .core: .upper
        case .quadriceps, .hamstrings, .glutes, .adductors, .calves: .lower
        case .fullBody, .other: nil
        }
    }

    var muscles: [Muscle] {
        Muscle.allCases.filter { $0.group == self }
    }

    /// 部位だけ分かっている種目（自作・旧データ）を数えるときの筋肉。全身・その他は図に塗らない。
    var representativeMuscle: Muscle? {
        switch self {
        case .chest: .midChest
        case .back: .lats
        case .shoulders: .sideDelts
        case .core: .abs
        case .fullBody, .other: nil
        default: muscles.first
        }
    }
}

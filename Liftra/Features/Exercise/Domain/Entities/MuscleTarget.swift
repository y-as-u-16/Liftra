/// 種目がその筋肉にどれだけ効くか（Issue #75）。並びは弱い順。
enum MuscleEmphasis: String, CaseIterable, Comparable, Sendable {
    case low
    case medium
    case high

    /// 筋肉マップと部位の集計で、1セットを何セット分と数えるか。
    var weight: Double {
        switch self {
        case .low: 0.3
        case .medium: 0.6
        case .high: 1.0
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.weight < rhs.weight
    }
}

struct MuscleTarget: Hashable, Sendable {
    let muscle: Muscle
    let emphasis: MuscleEmphasis

    /// 同じ筋肉は強い方を残し、強い順に並べる。同じ強さなら渡された順（同梱データでは効く順）を保つ。
    static func normalized(_ targets: [MuscleTarget]) -> [MuscleTarget] {
        var strongest: [Muscle: MuscleEmphasis] = [:]
        var firstSeen: [Muscle] = []
        for target in targets {
            if strongest[target.muscle] == nil { firstSeen.append(target.muscle) }
            strongest[target.muscle] = max(strongest[target.muscle] ?? target.emphasis, target.emphasis)
        }
        return MuscleEmphasis.allCases.reversed().flatMap { emphasis in
            firstSeen.filter { strongest[$0] == emphasis }.map { MuscleTarget(muscle: $0, emphasis: emphasis) }
        }
    }

    /// 図で筋肉をタップしたときの次の状態。主に効く筋肉を1回で決められるよう、多めから始めて弱い方へ回し、少なめの次で外す。
    static func cycling(_ muscle: Muscle, in targets: [MuscleTarget]) -> [MuscleTarget] {
        let current = targets.first { $0.muscle == muscle }?.emphasis
        let next: MuscleEmphasis? = switch current {
        case nil: .high
        case .high: .medium
        case .medium: .low
        case .low: nil
        }
        return setting(muscle, to: next, in: targets)
    }

    static func setting(_ muscle: Muscle, to emphasis: MuscleEmphasis?, in targets: [MuscleTarget]) -> [MuscleTarget] {
        let others = targets.filter { $0.muscle != muscle }
        let added = emphasis.map { [MuscleTarget(muscle: muscle, emphasis: $0)] } ?? []
        return normalized(others + added)
    }
}

import Foundation

/// 部位ごとの1週間あたりのセット数が、目安にどれだけ届いているか（Issue #30）。
/// 筋肥大の目安としてよく使われる「1部位あたり週10セット前後」を基準にする。
enum MuscleVolumeLevel: Int, Comparable, CaseIterable, Sendable {
    case none
    case low
    case moderate
    case enough

    static let weeklyTargetSets: Double = 10

    init(setsPerWeek: Double) {
        switch setsPerWeek {
        case ..<Double.ulpOfOne: self = .none
        case ..<(Self.weeklyTargetSets / 2): self = .low
        case ..<Self.weeklyTargetSets: self = .moderate
        default: self = .enough
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// 目安に届いていない部位を、少ない順に返す。一度もやっていない部位も含める。
    static func lacking(in setsPerWeek: [MuscleGroup: Double]) -> [MuscleGroup] {
        MuscleGroup.trainable
            .map { ($0, setsPerWeek[$0] ?? 0) }
            .filter { MuscleVolumeLevel(setsPerWeek: $0.1) < .enough }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }
}

extension MuscleGroup {
    /// 体の特定の場所を指す部位。全身とその他は図に置けないので除く。
    static let trainable: [MuscleGroup] = allCases.filter { $0 != .fullBody && $0 != .other }
}

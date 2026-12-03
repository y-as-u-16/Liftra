import Foundation

/// 部位ごとの1週間あたりのセット数が、目安にどれだけ届いているか（Issue #30）。
/// 筋肥大の目安としてよく使われる「1部位あたり週10セット前後」を基準にする。
enum MuscleVolumeLevel: Int, Comparable, CaseIterable, Sendable {
    case untrained
    case low
    case moderate
    case enough

    static let weeklyTargetSets: Double = 10

    /// 画面は小数1桁で出すので、判定も同じ桁に丸める。9.96 が「10.0」と出ながら足りない扱いにならないように。
    init(setsPerWeek: Double) {
        guard setsPerWeek.isFinite else { self = .untrained; return }
        switch (setsPerWeek * 10).rounded() / 10 {
        case ...0: self = .untrained
        case ..<(Self.weeklyTargetSets / 2): self = .low
        case ..<Self.weeklyTargetSets: self = .moderate
        default: self = .enough
        }
    }

    /// 目安に対してどれだけやったかを 0〜1 で返す。段階より細かく、多くやった部位ほど濃く塗るのに使う。
    static func progress(setsPerWeek: Double) -> Double {
        guard setsPerWeek.isFinite else { return 0 }
        return min(max(setsPerWeek / weeklyTargetSets, 0), 1)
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

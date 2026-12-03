import Foundation

/// 部位ごとの1週間あたりのセット数が、目安にどれだけ届いているか（Issue #30）。
/// 目安は利用者が選ぶ（Issue #33）。既定は筋肥大の目安としてよく使われる「1部位あたり週10セット前後」。
enum MuscleVolumeLevel: Int, Comparable, CaseIterable, Sendable {
    case untrained
    case low
    case moderate
    case enough

    static let defaultWeeklyTargetSets = 10
    static let weeklyTargetRange = 4...20

    /// 画面は小数1桁で出すので、判定も同じ桁に丸める。9.96 が「10.0」と出ながら足りない扱いにならないように。
    init(setsPerWeek: Double, target: Int = defaultWeeklyTargetSets) {
        guard setsPerWeek.isFinite else { self = .untrained; return }
        let target = Double(target)
        switch (setsPerWeek * 10).rounded() / 10 {
        case ...0: self = .untrained
        case ..<(target / 2): self = .low
        case ..<target: self = .moderate
        default: self = .enough
        }
    }

    /// 目安に対してどれだけやったかを 0〜1 で返す。段階より細かく、多くやった部位ほど濃く塗るのに使う。
    static func progress(setsPerWeek: Double, target: Int = defaultWeeklyTargetSets) -> Double {
        guard setsPerWeek.isFinite, target > 0 else { return 0 }
        return min(max(setsPerWeek / Double(target), 0), 1)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// 目安に届いていない部位を、少ない順に返す。一度もやっていない部位も含める。
    static func lacking(in setsPerWeek: [MuscleGroup: Double], target: Int = defaultWeeklyTargetSets) -> [MuscleGroup] {
        MuscleGroup.trainable
            .map { ($0, setsPerWeek[$0] ?? 0) }
            .filter { MuscleVolumeLevel(setsPerWeek: $0.1, target: target) < .enough }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }
}

extension MuscleGroup {
    /// 体の特定の場所を指す部位。全身とその他は図に置けないので除く。
    static let trainable: [MuscleGroup] = allCases.filter { $0 != .fullBody && $0 != .other }
}

/// ホームの筋肉マップで集計する直近の期間（Issue #33）。
enum MuscleMapPeriod: String, CaseIterable, Sendable {
    case oneWeek
    case oneMonth
    case threeMonths
    case oneYear

    static let `default` = MuscleMapPeriod.oneMonth

    func startDate(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let start: Date? = switch self {
        case .oneWeek: calendar.date(byAdding: .day, value: -7, to: today)
        case .oneMonth: calendar.date(byAdding: .month, value: -1, to: today)
        case .threeMonths: calendar.date(byAdding: .month, value: -3, to: today)
        case .oneYear: calendar.date(byAdding: .year, value: -1, to: today)
        }
        return start ?? today
    }
}

/// 期間中の部位ごとのセット数を、1週間あたりに均す。
enum MuscleVolume {
    /// 週の数は端数のまま割る。1か月（約4.3週）を5週として割ると、実際より少なく見えるため。
    /// 集計には今日の記録も入るので、日数にも今日を含める。含めないと直近1週間で最大8日分を7日で割ってしまう。
    static func setsPerWeek(
        setsByMuscleGroup: [MuscleGroup: Int],
        from start: Date,
        to now: Date,
        calendar: Calendar
    ) -> [MuscleGroup: Double] {
        let elapsed = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now)).day ?? 0
        let weeks = max(1, Double(elapsed + 1) / 7)
        return setsByMuscleGroup.mapValues { Double($0) / weeks }
    }

    /// 目安に届いた部位の数。全身図に出す部位だけを数える。
    static func onTargetCount(in setsPerWeek: [MuscleGroup: Double], target: Int) -> Int {
        MuscleGroup.trainable.count { MuscleVolumeLevel(setsPerWeek: setsPerWeek[$0] ?? 0, target: target) == .enough }
    }
}

import SwiftUI

extension AnalyticsPeriod {
    var shortTitle: LocalizedStringResource {
        switch self {
        case .oneMonth: "1M"
        case .threeMonths: "3M"
        case .sixMonths: "6M"
        case .oneYear: "1Y"
        case .all: "All"
        }
    }

    /// ひとことまとめや見出しで、どの期間の話かを言葉で示す。
    var title: LocalizedStringResource {
        switch self {
        case .oneMonth: "Past month"
        case .threeMonths: "Past 3 months"
        case .sixMonths: "Past 6 months"
        case .oneYear: "Past year"
        case .all: "All time"
        }
    }
}

extension ProgressMetric {
    var title: LocalizedStringResource {
        switch self {
        case .estimatedOneRepMax: "Est. 1RM"
        case .maxWeight: "Top Weight"
        case .maxReps: "Most Reps"
        case .leastAssistance: "Least Assistance"
        }
    }

    var unit: String {
        self == .maxReps ? String(localized: "reps") : "kg"
    }

    /// 値と増減で桁が揃うよう、指標ごとに桁を決める（Issue #79）。「95」と「92.5」が並ぶと別の精度に見えるため、
    /// 重量は小数1桁以上（1.25kg 刻みのプレートは2桁）、計算値の推定1RMは常に小数1桁にする。
    func format(_ value: Double) -> String {
        switch self {
        case .maxReps: "\(Int(value.rounded()))"
        case .estimatedOneRepMax: value.formatted(.number.precision(.fractionLength(1)))
        case .maxWeight, .leastAssistance: value.formatted(.number.precision(.fractionLength(1...2)))
        }
    }

    /// 増えていないのに「+0」と出すと伸びたように読めるため、0 は「±0」にする（Issue #84）。
    func formatChange(_ change: Double) -> String {
        guard !isZeroWhenShown(change) else { return "±\(format(0))" }
        return "\(change > 0 ? "+" : "−")\(format(abs(change)))"
    }

    /// 表示する桁で丸めると 0 になるか。0.04kg の差に矢印を付けないため。
    func isZeroWhenShown(_ change: Double) -> Bool {
        let digits: Double = switch self {
        case .maxReps: 0
        case .estimatedOneRepMax: 1
        case .maxWeight, .leastAssistance: 2
        }
        let scale = pow(10, digits)
        return (abs(change) * scale).rounded() == 0
    }

    /// グラフの点の元になったセット。重量が無いセット（自重）は回数だけを出す。
    func sourceText(of point: ExerciseProgressPoint) -> String? {
        sourceSet(of: point).flatMap(SetText.make)
    }
}

enum SetText {
    /// 「60 kg × 10」。重量が無いセット（自重）は回数だけ。
    static func make(_ set: LoggedSetValue) -> String? {
        guard let reps = set.reps else { return nil }
        guard let weight = set.weightKg, weight > 0 else { return String(localized: "\(String(reps)) reps") }
        return "\(WorkoutFormat.weight(weight)) kg × \(reps)"
    }

    /// 「75 kg × 8, 8, 7 / 70 kg × 10」。続けて同じ重さのセットは回数だけを並べる。
    static func summary(_ sets: [LoggedSetValue]) -> String {
        var groups: [(weight: Double?, reps: [Int])] = []
        for set in sets {
            guard let reps = set.reps else { continue }
            let weight = set.weightKg.flatMap { $0 > 0 ? $0 : nil }
            if let last = groups.last, last.weight == weight {
                groups[groups.count - 1].reps.append(reps)
            } else {
                groups.append((weight, [reps]))
            }
        }
        return groups.map { group in
            let reps = group.reps.map(String.init).joined(separator: ", ")
            guard let weight = group.weight else { return String(localized: "\(reps) reps") }
            return "\(WorkoutFormat.weight(weight)) kg × \(reps)"
        }.joined(separator: " / ")
    }
}

/// 増減。増えたときだけ上向きの矢印を出す（Issue #84）。
struct ChangeLabel: View {
    let change: Double
    let metric: ProgressMetric
    /// 何と比べた差か。読み上げにも使う。
    let comparison: LocalizedStringResource

    var body: some View {
        let text = "\(metric.formatChange(change)) \(metric.unit)"
        HStack(spacing: Spacing.xs) {
            if let symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            }
            Text(verbatim: text)
                .monospacedDigit()
            Text(comparison)
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .font(.subheadline.weight(.semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(comparison) + Text(verbatim: " \(text)"))
    }

    private var symbol: String? {
        guard !metric.isZeroWhenShown(change) else { return nil }
        return change > 0 ? "arrow.up.right" : "arrow.down.right"
    }
}

/// 自己ベストからの週数（Issue #81）。
struct StagnationText: View {
    let weeks: Int

    var body: some View {
        Group {
            if weeks == 0 {
                Text("New best within the last week")
            } else {
                Text("No new best for \(weeks) weeks")
            }
        }
        .font(.footnote)
        .foregroundStyle(weeks >= Self.notableWeeks ? Color.liftraVoiceText : Color.liftraSecondaryText)
    }

    /// 停滞として目に留めたい長さ。1か月更新が無ければ、メニューを見直す目安になる。
    static let notableWeeks = 4
}

extension MuscleBalanceRow {
    var setsText: String {
        setsPerWeek.formatted(.number.precision(.fractionLength(1)))
    }
}

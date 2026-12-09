import Foundation

/// 成長グラフの縦軸（Issue #79）。自動に任せると最大の点が枠の上端に乗って目盛りの数字と重なり、
/// 目盛りも粗くなって点の値が読み取りにくかった。点を枠の内側に収め、切りのよい間隔で目盛りを引く。
enum ProgressChartScale {
    struct Axis: Equatable {
        let domain: ClosedRange<Double>
        let ticks: [Double]
    }

    private static let tickCount = 4.0
    private static let paddingRatio = 0.1

    static func domain(for values: [Double]) -> ClosedRange<Double>? {
        axis(for: values)?.domain
    }

    static func axis(for values: [Double]) -> Axis? {
        guard let low = values.min(), let high = values.max(), low.isFinite, high.isFinite else { return nil }
        // 点が1つだけ・全部同じ値でも、上下に幅を取って線が枠に張り付かないようにする。
        let span = max(high - low, abs(high) * paddingRatio, 1)
        let step = niceStep(span / tickCount)
        let padding = span * paddingRatio
        let lower = max(0, ((low - padding) / step).rounded(.down) * step)
        let upper = ((high + padding) / step).rounded(.up) * step
        let ticks = stride(from: lower, through: upper + step / 2, by: step).map { $0 }
        return Axis(domain: lower...upper, ticks: ticks)
    }

    /// 1・2・2.5・5 の10の累乗倍のうち、raw 以上で一番小さい間隔。
    private static func niceStep(_ raw: Double) -> Double {
        let magnitude = pow(10, (log10(raw)).rounded(.down))
        let residual = raw / magnitude
        let multiplier = [1, 2, 2.5, 5, 10].first { residual <= $0 } ?? 10
        return multiplier * magnitude
    }
}

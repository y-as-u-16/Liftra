import Foundation

struct BodyMeasurement: Equatable, Sendable {
    let value: Double
    let measuredAt: Date
}

/// ヘルスケアにある最新の体重と体脂肪率。読み込みを拒否された種類は nil になる（拒否と未記録は区別できない）。
struct BodyComposition: Equatable, Sendable {
    let weightKg: BodyMeasurement?
    /// 0〜1 の割合。
    let bodyFatRatio: BodyMeasurement?

    static let empty = BodyComposition(weightKg: nil, bodyFatRatio: nil)
}

enum HealthAccessStatus: Equatable, Sendable {
    /// iPad の一部など、ヘルスケア自体が無い端末。
    case unavailable
    case notRequested
    /// 許可の画面を一度出した。読み込みの可否は HealthKit が明かさないため、ここまでしか分からない。
    case requested
}

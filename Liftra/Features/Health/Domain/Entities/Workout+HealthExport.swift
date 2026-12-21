import Foundation

extension Workout {
    /// ヘルスケアに書く時間帯。最後のセットから猶予を超えて空いた分は含めない。
    var healthExportInterval: DateInterval? {
        activeUntil.map { DateInterval(start: startedAt, end: $0) }
    }

    /// ヘルスケアに一時停止として書く空き時間。書く時間帯に収まるものだけ。
    var healthExportPauses: [DateInterval] {
        guard let interval = healthExportInterval else { return [] }
        return breaks.filter { $0.duration > 0 && $0.start >= interval.start && $0.end <= interval.end }
    }
}

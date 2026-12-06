import Foundation

extension Workout {
    /// 終了を押し忘れて翌日に終えても、何時間もの筋トレとしてヘルスケアに入れないための猶予。
    static let healthExportGraceAfterLastSet: TimeInterval = 10 * 60

    /// ヘルスケアに書く時間帯。最後のセットから猶予を超えて空いた分は含めない。
    var healthExportInterval: DateInterval? {
        guard let finishedAt else { return nil }
        let end = lastCompletedSet?.set.completedAt
            .map { min(finishedAt, $0.addingTimeInterval(Self.healthExportGraceAfterLastSet)) }
            ?? finishedAt
        return DateInterval(start: startedAt, end: max(end, startedAt))
    }
}

import Foundation

/// iPhone から Watch へ送る、その時点の表示内容（docs/watch.md 2章）。
/// 文言は iPhone 側で組み立て済みのものを入れる。Watch に多言語の文言や記録のルールを持たせないため。
struct WatchSnapshot: Codable, Equatable, Sendable {
    let sentAt: Date
    /// 実施中のトレーニング。実施していなければ nil。
    let session: Session?

    struct Session: Codable, Equatable, Sendable {
        let title: String
        /// 次のセットの種目。予定のセットが残っていなければ nil。
        let exerciseName: String?
        /// 「セット 2 / 3」「5セット完了」
        let progressText: String
        /// 「60kg × 10回」。重量か回数が決まっていなければ nil。
        let nextSetText: String?
        /// 「前回 57.5kg × 10回」。前回の記録が無ければ nil。
        let previousText: String?
        /// 休憩中のときだけ入る。
        let rest: Rest?
    }

    struct Rest: Codable, Equatable, Sendable {
        let startedAt: Date
        let endsAt: Date
    }

    /// 問い合わせの返事と applicationContext は届く順番が保証されない。手元より前に送られたものは捨てるために使う。
    func isOlder(than other: WatchSnapshot) -> Bool {
        sentAt < other.sentAt
    }
}

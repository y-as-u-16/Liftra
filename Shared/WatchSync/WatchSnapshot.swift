import Foundation

/// iPhone から Watch へ送る、その時点の表示内容（docs/watch.md 2章）。
/// 文言は iPhone 側で組み立て済みのものを入れる。Watch に多言語の文言や記録のルールを持たせないため。
struct WatchSnapshot: Codable, Equatable, Sendable {
    let sentAt: Date
    /// 実施中のトレーニング。実施していなければ nil。
    let session: Session?
    /// 最近処理を終えた命令。
    var receipts: [WatchReceipt] = []

    struct Session: Codable, Equatable, Sendable {
        let workoutID: UUID
        let title: String
        /// 残っている予定のセットを、組む順に並べたもの。先頭が次のセット。
        /// 圏外で記録しても次のセットに進めるよう、残りをまとめて送る。
        let upcoming: [UpcomingSet]
        /// 予定のセットが残っていないときに出す「5セット完了」。
        let doneText: String
        /// 直前に記録したセット。「前回と同じ」と取り消しの対象で、無ければ nil。
        let last: LastSet?
        /// 休憩中のときだけ入る。
        let rest: Rest?
    }

    struct UpcomingSet: Codable, Equatable, Sendable {
        /// どのセットかを見分ける。中身で見分けると、同じ内容のウォームアップが続くときに区別できない。
        let setID: UUID
        let exercise: WatchExercise
        /// セットの種類。Watch は中身を解釈せず、記録するときにそのまま送り返す。
        let kind: String
        /// 「セット 2 / 3」
        let progressText: String
        /// 重量と回数の初期値。決まっていなければ nil。
        let weightKg: Double?
        let reps: Int?
        /// 重さを変えて記録したとき、同じ重さの残りの予定にも引き継ぐか。重さを決めていない予定には引き継がない。
        let carriesWeight: Bool
        /// 「前回 57.5kg × 10回」。前回の記録が無ければ nil。
        let previousText: String?
    }

    struct LastSet: Codable, Equatable, Sendable {
        let exercise: WatchExercise
        let kind: String
        let weightKg: Double?
        let reps: Int?
        /// 記録した時刻。取り消すセットを iPhone に伝えるのに使う。
        let recordedAt: Date
        /// 「ベンチプレス 60kg × 10回」。圏外で記録した直後など、文言がまだ無いときは nil。
        let text: String?

        /// 「前回と同じ」で送る命令。iPhone で別のセットを記録していても、Watch に出ていたセットを繰り返す。
        var repeatAction: WatchCommand.Action? {
            guard let weightKg, let reps else { return nil }
            return .logSet(exercise, kind: kind, weightKg: weightKg, reps: reps)
        }

        /// 送受信で時刻の小数が丸まるため、その分の差は同じとみなす。
        func isRecorded(at date: Date) -> Bool {
            abs(recordedAt.timeIntervalSince(date)) < 0.001
        }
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

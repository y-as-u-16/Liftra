import Foundation

/// Watch から iPhone へ送る命令（docs/watch.md 2章）。
/// 返事が失われたときや圏外で預けたときに同じ命令が2回届くことがあるため、
/// iPhone は `id` で重複を弾く。送り直すときも同じ `id` と `issuedAt` を使う。
struct WatchCommand: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    /// Watch で操作した時刻。圏外で預けた命令が後から届いても、この時刻で記録する。
    let issuedAt: Date
    /// 操作したときに表示していたトレーニング。届くまでに終わっていても、別のトレーニングに入れないため。
    let workoutID: UUID
    let action: Action

    enum Action: Codable, Equatable, Sendable {
        /// 画面に出ていた種目に記録する。iPhone の「今の種目」とは違うことがある。
        case logSet(WatchExercise, kind: String, weightKg: Double, reps: Int)
        /// Watch に出ていた直前のセットを取り消す。「直前」とだけ送ると、届くまでに iPhone で記録したセットが消える。
        case undoSet(recordedAt: Date)
        case skipRest
        case extendRest
    }
}

/// 命令の対象の種目。iPhone で種目が消えていても記録を残せるよう、名前も送り返す。
struct WatchExercise: Codable, Hashable, Sendable {
    let workoutExerciseID: UUID
    let exerciseID: UUID
    let name: String
}

/// iPhone が処理を終えた命令。Watch はこれを受け取るまで命令を手元に残す。
struct WatchReceipt: Codable, Equatable, Sendable {
    let commandID: UUID
    /// 反映できなかった理由。反映できたら nil。
    let failure: String?
}

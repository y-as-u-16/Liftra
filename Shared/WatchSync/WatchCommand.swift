import Foundation

/// Watch から iPhone へ送る命令（docs/watch.md 2章）。
/// 返事が失われたときや圏外で預けたときに同じ命令が2回届くことがあるため、
/// iPhone は `id` で重複を弾く。送り直すときも同じ `id` と `issuedAt` を使う。
struct WatchCommand: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    /// Watch で操作した時刻。圏外で預けた命令が後から届いても、この時刻で記録する。
    let issuedAt: Date
    let action: Action

    enum Action: Codable, Equatable, Sendable {
        case logSet(weightKg: Double, reps: Int)
        case repeatLastSet
        case undoLastSet
        case skipRest
        case extendRest
    }
}

import Foundation
import OSLog
import Synchronization

/// 処理を終えた Watch の命令の控え。同じ命令がもう一度届いたときに、記録せず前と同じ結果を返すために使う。
/// アプリが終了した後に再送が届くこともあるため、端末に保存する。
final class WatchCommandLedger: Sendable {
    /// 圏外で1回のトレーニングを丸ごと記録しても、まとめて2回届く分まで覚えていられる数。
    static let limit = 500
    /// スナップショットに載せる数。
    static let recentLimit = 50
    static let storageKey = "watchCommandReceipts"

    /// UserDefaults は Sendable でないため、スイート名だけを持って使うたびに開く。nil は標準。
    private let suiteName: String?
    private let receipts: Mutex<[WatchReceipt]>

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
        receipts = Mutex(Self.load(from: Self.defaults(suiteName)))
    }

    var recent: [WatchReceipt] {
        receipts.withLock { Array($0.suffix(Self.recentLimit)) }
    }

    func receipt(for commandID: UUID) -> WatchReceipt? {
        receipts.withLock { $0.last { $0.commandID == commandID } }
    }

    func record(_ receipt: WatchReceipt) {
        receipts.withLock { current in
            current = Array((current + [receipt]).suffix(Self.limit))
            do {
                Self.defaults(suiteName).set(try JSONEncoder().encode(current), forKey: Self.storageKey)
            } catch {
                Logger.watch.error("Failed to save Watch receipts: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func defaults(_ suiteName: String?) -> UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    private static func load(from defaults: UserDefaults) -> [WatchReceipt] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        do {
            return try JSONDecoder().decode([WatchReceipt].self, from: data)
        } catch {
            Logger.watch.error("Failed to read Watch receipts: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }
}

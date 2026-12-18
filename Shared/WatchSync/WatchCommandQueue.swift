import Foundation

/// iPhone が処理を終えたと分かるまで Watch に残す命令の列（docs/watch.md 2章）。
/// 送るときは必ず列の先頭から送る。後の命令だけが先に届くと、取り消しが別のセットを消すため。
struct WatchCommandQueue: Codable, Equatable, Sendable {
    /// 1回に送る命令の上限。sendMessage と transferUserInfo で送れる大きさ（約 65KB）に収める。
    static let batchLimit = 50

    private(set) var entries: [Entry] = []

    struct Entry: Codable, Equatable, Sendable {
        let command: WatchCommand
        /// `transferUserInfo` で OS に預けたか。同じ内容を預け直さないために持つ。
        let isHandedOver: Bool
    }

    var commands: [WatchCommand] { entries.map(\.command) }
    var batch: [WatchCommand] { Array(commands.prefix(Self.batchLimit)) }
    /// OS に預ける命令。新しい分だけを預けると、前の命令の保存に失敗したときに後の命令だけが実行されるため、先頭からまとめて預け直す。
    var handOverBatch: [WatchCommand] {
        entries.prefix(Self.batchLimit).contains { !$0.isHandedOver } ? batch : []
    }

    func appending(_ command: WatchCommand) -> Self {
        Self(entries: entries + [Entry(command: command, isHandedOver: false)])
    }

    func markingHandedOver(_ ids: Set<UUID>) -> Self {
        Self(entries: entries.map { entry in
            ids.contains(entry.command.id) ? Entry(command: entry.command, isHandedOver: true) : entry
        })
    }

    /// 処理を終えた命令を外し、そのうち反映できなかったものの理由を返す。
    /// 同じ受領が何度届いても、理由は列にある最初の1回だけ返る。
    func resolving(_ receipts: [WatchReceipt]) -> (queue: Self, resolvedIDs: Set<UUID>, failures: [String]) {
        let waiting = Set(entries.map(\.command.id))
        let matched = receipts.reduce(into: [UUID: WatchReceipt]()) { result, receipt in
            if waiting.contains(receipt.commandID) { result[receipt.commandID] = receipt }
        }
        return (
            Self(entries: entries.filter { matched[$0.command.id] == nil }),
            Set(matched.keys),
            entries.compactMap { matched[$0.command.id]?.failure }
        )
    }
}

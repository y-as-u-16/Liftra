import Foundation

/// Watch から iPhone への依頼。返事はどちらも最新のスナップショット。
enum WatchRequest: Codable, Equatable, Sendable {
    /// 最新のスナップショットを返してもらう。Watch アプリを開いたときに使う。
    case snapshot
    /// 命令を先頭から順に実行してもらう。
    case run([WatchCommand])

    var commands: [WatchCommand]? {
        guard case .run(let commands) = self else { return nil }
        return commands
    }
}

/// WatchConnectivity の辞書と、命令・スナップショットの型を相互に変換する。
/// WatchConnectivity はプロパティリストの型しか送れないため、JSON の Data に包んで1つのキーに入れる。
enum WatchSyncPayload {
    static let snapshotKey = "snapshot"
    static let requestKey = "request"

    static func dictionary(for snapshot: WatchSnapshot) throws -> [String: Any] {
        [snapshotKey: try encoder.encode(snapshot)]
    }

    static func dictionary(for request: WatchRequest) throws -> [String: Any] {
        [requestKey: try encoder.encode(request)]
    }

    /// 形が合わない値（古い版のアプリが送ったものなど）は nil にして捨てる。
    static func snapshot(from dictionary: [String: Any]) -> WatchSnapshot? {
        decode(WatchSnapshot.self, at: snapshotKey, in: dictionary)
    }

    static func request(from dictionary: [String: Any]) -> WatchRequest? {
        decode(WatchRequest.self, at: requestKey, in: dictionary)
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, at key: String, in dictionary: [String: Any]) -> Value? {
        guard let data = dictionary[key] as? Data else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}

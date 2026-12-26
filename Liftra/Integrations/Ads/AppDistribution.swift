import Foundation
import OSLog

/// アプリの配布元。TestFlight のビルドはそのまま App Store に出せるため、ビルド時には分けられず、起動後に見分ける。
enum AppDistribution {
    case testFlight
    case appStore
    case unknown

    init(receiptFileName: String?) {
        switch receiptFileName {
        case "sandboxReceipt": self = .testFlight
        case "receipt": self = .appStore
        default: self = .unknown
        }
    }
}

extension AppDistribution {
    private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Ads")

    /// 読み取りは数秒止まることがあるため、画面のスレッドの外で行う。
    /// https://github.com/firebase/firebase-ios-sdk/issues/16726
    static func read(
        receiptFileName: @escaping @Sendable () -> String? = bundleReceiptFileName
    ) async -> AppDistribution {
        let name = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: receiptFileName())
            }
        }
        let distribution = AppDistribution(receiptFileName: name)
        logger.notice("Distribution: \(String(describing: distribution), privacy: .public)")
        return distribution
    }

    /// iOS 18 で非推奨だが、代わりの `AppTransaction.shared` は通信やサインインが要ることがあり、TestFlight で失敗した報告もあるため使わない。
    /// TestFlight ではファイルが無いことがあるので、有無は見ない。調べた内容は Issue #143。
    @Sendable
    private static func bundleReceiptFileName() -> String? {
        Bundle.main.appStoreReceiptURL?.lastPathComponent
    }
}

import Foundation
import Testing
@testable import Liftra

struct AppDistributionTests {
    @Test func レシートのファイル名から配布元を見分ける() {
        #expect(AppDistribution(receiptFileName: "sandboxReceipt") == .testFlight)
        #expect(AppDistribution(receiptFileName: "receipt") == .appStore)
    }

    @Test func 知らない名前や読めないときは不明にする() {
        #expect(AppDistribution(receiptFileName: nil) == .unknown)
        #expect(AppDistribution(receiptFileName: "") == .unknown)
        #expect(AppDistribution(receiptFileName: "Receipt") == .unknown)
        #expect(AppDistribution(receiptFileName: "sandboxReceipt2") == .unknown)
    }

    @MainActor
    @Test func 画面のスレッドの外で読む() async {
        let distribution = await AppDistribution.read {
            Thread.isMainThread ? nil : "receipt"
        }
        #expect(distribution == .appStore)
    }
}

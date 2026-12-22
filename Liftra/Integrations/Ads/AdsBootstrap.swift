import GoogleMobileAds

enum AdsBootstrap {
    @MainActor
    static func start(isRunningTests: Bool) {
        // テストのたびに広告サーバーへ通信しないよう、テスト中は始動しない。
        guard !isRunningTests else { return }
        MobileAds.shared.start()
    }
}

import GoogleMobileAds

enum AdsBootstrap {
    @MainActor
    static func start(bannerUnitID: String?) {
        // 広告を出さない起動（テスト・デモ）では広告サーバーへ通信しない。
        guard bannerUnitID != nil else { return }
        MobileAds.shared.start()
    }
}

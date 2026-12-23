import CoreGraphics

/// 広告が届くまで枠を開かないための状態。
struct BannerAdState: Equatable {
    private(set) var height: CGFloat = 0
    private(set) var attempt = 0
    private var hasFailed = false

    var isVisible: Bool { height > 0 }

    /// 場所を空けておく画面でも、届かないと分かったら空白を残さず閉じる。
    func openHeight(reserving reserved: CGFloat?) -> CGFloat {
        guard let reserved else { return height }
        return hasFailed ? 0 : reserved
    }

    func received(height: CGFloat) -> BannerAdState {
        var next = self
        next.height = max(0, height)
        next.hasFailed = false
        return next
    }

    /// 自動更新だけが失敗したときは、前の広告が残っているので枠を閉じない。
    func failed() -> BannerAdState {
        var next = self
        next.hasFailed = !isVisible
        return next
    }

    func retriedIfFailed() -> BannerAdState {
        guard hasFailed else { return self }
        var next = self
        next.hasFailed = false
        next.attempt += 1
        return next
    }
}

/// 広告オフの月額サブスクリプション（Issue #120）。
enum AdFreeSubscription {
    /// App Store Connect に登録すると変えられない。
    static let productID = "liftra.pro.monthly"
}

/// 購入画面に出す商品の情報。通貨も書式も国によって違うため、価格は StoreKit の表示用の文字のまま持つ。
struct AdFreeOffer: Equatable, Sendable {
    let name: String
    let displayPrice: String
}

enum AdFreeOfferState: Equatable {
    case loading
    case available(AdFreeOffer)
    case unavailable
}

enum AdFreePurchaseOutcome: Equatable, Sendable {
    case purchased
    case cancelled
    /// 保護者の承認待ちなど。承認されると、あとから更新として届く。
    case pending
    /// スクリーンタイムなどで、この端末での購入が止められている。
    case notAllowed
    case failed
}

enum AdFreeRestoreOutcome: Equatable, Sendable {
    case restored
    case nothingToRestore
    case cancelled
    case failed
}

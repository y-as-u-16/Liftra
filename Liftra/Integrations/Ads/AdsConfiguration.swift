import SwiftUI

/// 広告を出すかどうかの切り替えはここだけに置く。画面側は枠 ID の有無だけを見る。
enum AdsConfiguration {
    static let bannerUnitIDKey = "LiftraAdMobBannerUnitID"
    /// デモデータで広告の見た目を確かめるときの起動引数。
    static let demoAdsKey = "LiftraDemoAds"

    static func bannerUnitID(infoValue: Any?, isRunningTests: Bool, isDemo: Bool, showsAdsInDemo: Bool) -> String? {
        guard !isRunningTests else { return nil }
        // デモは App Store のスクリーンショットに使うため、既定では広告を出さない。
        guard !isDemo || showsAdsInDemo else { return nil }
        guard let unitID = infoValue as? String, !unitID.isEmpty else { return nil }
        return unitID
    }
}

extension EnvironmentValues {
    /// nil のときは広告を出さない。
    @Entry var bannerAdUnitID: String?
}

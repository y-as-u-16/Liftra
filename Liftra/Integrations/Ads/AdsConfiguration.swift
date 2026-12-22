import SwiftUI

/// 広告を出すかどうかの切り替えはここだけに置く。画面側は枠 ID の有無だけを見る。
enum AdsConfiguration {
    static let bannerUnitIDKey = "LiftraAdMobBannerUnitID"
    /// デモデータで広告の見た目を確かめるときの起動引数。
    static let demoAdsKey = "LiftraDemoAds"
    private static let exercisesPerRecordingAd = 3

    static func bannerUnitID(infoValue: Any?, isRunningTests: Bool, isDemo: Bool, showsAdsInDemo: Bool) -> String? {
        guard !isRunningTests else { return nil }
        // デモは App Store のスクリーンショットに使うため、既定では広告を出さない。
        guard !isDemo || showsAdsInDemo else { return nil }
        guard let unitID = infoValue as? String, !unitID.isEmpty else { return nil }
        return unitID
    }

    /// 記録の流れを切らないよう、セットの間ではなく数種目ごとの区切りにだけ出す。番号は1から数える。
    static func showsRecordingAd(afterExercise number: Int) -> Bool {
        number > 0 && number.isMultiple(of: exercisesPerRecordingAd)
    }
}

extension EnvironmentValues {
    /// nil のときは広告を出さない。
    @Entry var bannerAdUnitID: String?
}

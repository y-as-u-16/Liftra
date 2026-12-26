import SwiftUI

/// 広告を出すかどうかと、どの枠 ID を使うかはここだけで決める。画面側は枠 ID の有無だけを見る。
enum AdsConfiguration {
    static let bannerUnitIDKey = "LiftraAdMobBannerUnitID"
    /// デモデータで広告の見た目を確かめるときの起動引数。
    static let demoAdsKey = "LiftraDemoAds"
    /// Google が公開しているテスト用の枠 ID。
    /// https://developers.google.com/admob/ios/test-ads
    private static let testBannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    private static let exercisesPerRecordingAd = 3

    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif

    static func bannerUnitID(
        infoValue: Any?,
        isRunningTests: Bool,
        isDemo: Bool,
        showsAdsInDemo: Bool,
        isDebugBuild: Bool,
        readDistribution: () async -> AppDistribution
    ) async -> String? {
        guard !isRunningTests else { return nil }
        // デモは App Store のスクリーンショットに使うため、既定では広告を出さない。
        guard !isDemo || showsAdsInDemo else { return nil }
        guard let configuredUnitID = infoValue as? String, !configuredUnitID.isEmpty else { return nil }
        guard !isDebugBuild else { return configuredUnitID }
        switch await readDistribution() {
        case .testFlight: return testBannerUnitID
        case .appStore: return configuredUnitID
        // 本番だと自分の表示が無効なトラフィックになりえ、テスト用だと利用者に見えてしまう。
        case .unknown: return nil
        }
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

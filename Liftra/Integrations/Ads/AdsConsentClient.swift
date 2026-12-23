import AppTrackingTransparency
import GoogleMobileAds
import UserMessagingPlatform

/// 同意と追跡の確認に使う外部 SDK の呼び出し。順番の決まりは `AdsGate` に置き、ここには持たせない。
struct AdsConsentClient {
    var updateConsentInfo: @MainActor () async throws -> Void
    var presentConsentFormIfRequired: @MainActor () async throws -> Void
    var canRequestAds: @MainActor () -> Bool
    var requiresPrivacyOptions: @MainActor () -> Bool
    var presentPrivacyOptions: @MainActor () async throws -> Void
    var allowsTrackingRequest: @MainActor () -> Bool
    var hasAnsweredTracking: @MainActor () -> Bool
    var requestTracking: @MainActor () async -> Void
    var startAds: @MainActor () -> Void
}

extension AdsConsentClient {
    /// ヨーロッパからの利用として扱い、同意画面を確かめるときの起動引数。
    static let debugEEAKey = "LiftraDebugEEA"

    static let live = AdsConsentClient(
        updateConsentInfo: {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: requestParameters())
        },
        presentConsentFormIfRequired: { try await ConsentForm.loadAndPresentIfRequired(from: nil) },
        canRequestAds: { ConsentInformation.shared.canRequestAds },
        requiresPrivacyOptions: { ConsentInformation.shared.privacyOptionsRequirementStatus == .required },
        presentPrivacyOptions: { try await ConsentForm.presentPrivacyOptionsForm(from: nil) },
        allowsTrackingRequest: { TrackingEligibility.allowsRequest(in: .standard) },
        hasAnsweredTracking: { ATTrackingManager.trackingAuthorizationStatus != .notDetermined },
        requestTracking: { _ = await ATTrackingManager.requestTrackingAuthorization() },
        startAds: { MobileAds.shared.start() }
    )

    @MainActor
    private static func requestParameters() -> RequestParameters {
        let parameters = RequestParameters()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: debugEEAKey) {
            let settings = DebugSettings()
            settings.geography = .EEA
            parameters.debugSettings = settings
        }
        #endif
        return parameters
    }
}

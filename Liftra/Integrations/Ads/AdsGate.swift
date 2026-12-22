import Observation
import OSLog

/// 広告を読み込む前に、ヨーロッパの同意 → 追跡の確認の順で済ませる。済むまでは枠 ID を渡さない。
@MainActor
@Observable
final class AdsGate {
    /// nil の間、画面は広告を出さない。
    private(set) var bannerUnitID: String?
    /// 同意を後から変えられるようにする義務がある地域だけ true。
    private(set) var showsPrivacyOptions = false

    @ObservationIgnored private let configuredUnitID: String?
    @ObservationIgnored private let client: AdsConsentClient
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var hasStartedAds = false
    private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Ads")

    init(unitID: String?, client: AdsConsentClient) {
        configuredUnitID = unitID
        self.client = client
    }

    /// 確認の画面が出うるか。記録中など、割り込みたくない場面で待つかどうかの判断に使う。
    var mayPrompt: Bool { !client.hasAnsweredTracking() }

    func prepare() async {
        guard configuredUnitID != nil, bannerUnitID == nil, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }
        do {
            try await client.updateConsentInfo()
            try await client.presentConsentFormIfRequired()
        } catch {
            // 圏外などで失敗しても、前回までの同意が残っていれば広告は出せる。出せないときは次に開いたときにやり直す。
            Self.logger.notice("Consent update failed: \(error.localizedDescription, privacy: .public)")
        }
        guard client.canRequestAds() else { return applyConsent() }
        if !client.hasAnsweredTracking() {
            await client.requestTracking()
        }
        applyConsent()
    }

    func presentPrivacyOptions() async throws {
        defer { applyConsent() }
        try await client.presentPrivacyOptions()
    }

    private func applyConsent() {
        showsPrivacyOptions = client.requiresPrivacyOptions()
        guard client.canRequestAds() else {
            bannerUnitID = nil
            return
        }
        if !hasStartedAds {
            hasStartedAds = true
            client.startAds()
        }
        bannerUnitID = configuredUnitID
    }
}

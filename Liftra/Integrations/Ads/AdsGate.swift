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

    @ObservationIgnored private let resolveUnitID: @MainActor () async -> String?
    @ObservationIgnored private var resolvedUnitID: String?
    @ObservationIgnored private let client: AdsConsentClient
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var hasStartedAds = false
    private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Ads")

    init(resolveUnitID: @escaping @MainActor () async -> String?, client: AdsConsentClient) {
        self.resolveUnitID = resolveUnitID
        self.client = client
    }

    var mayPrompt: Bool { !client.hasAnsweredTracking() }

    /// 確認の画面が割り込むのと、広告の枠が途中で開いて内容がずれるのを避けるため、割り込めない場面では途中でやめる。
    /// 割り込めるようになったら呼び直す。
    func prepare(canInterrupt: @MainActor () -> Bool) async {
        guard bannerUnitID == nil, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }
        // 広告を出さない版では、同意も追跡も聞かない。
        if resolvedUnitID == nil { resolvedUnitID = await resolveUnitID() }
        guard resolvedUnitID != nil else { return }
        do {
            try await client.updateConsentInfo()
            guard canInterrupt() else { return }
            try await client.presentConsentFormIfRequired()
        } catch {
            // 圏外などで失敗しても、前回までの同意が残っていれば広告は出せる。出せないときは次に開いたときにやり直す。
            Self.logger.notice("Consent update failed: \(error.localizedDescription, privacy: .public)")
        }
        guard canInterrupt() else { return }
        await requestTrackingIfConsented()
        applyConsent()
    }

    func presentPrivacyOptions() async throws {
        defer { applyConsent() }
        try await client.presentPrivacyOptions()
        await requestTrackingIfConsented()
    }

    private var needsTrackingAnswer: Bool {
        client.allowsTrackingRequest() && !client.hasAnsweredTracking()
    }

    private func requestTrackingIfConsented() async {
        guard client.canRequestAds(), needsTrackingAnswer else { return }
        await client.requestTracking()
    }

    private func applyConsent() {
        showsPrivacyOptions = client.requiresPrivacyOptions()
        // アプリが前面に無いと、追跡の確認は出ないまま終わる。答えが無いうちは始めず、次の機会に聞き直す。
        guard client.canRequestAds(), !needsTrackingAnswer else {
            bannerUnitID = nil
            return
        }
        if !hasStartedAds {
            hasStartedAds = true
            client.startAds()
        }
        bannerUnitID = resolvedUnitID
    }
}

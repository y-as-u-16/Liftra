import Observation
import OSLog

/// 広告を読み込む前に、ヨーロッパの同意 → 追跡の確認の順で済ませる。済むまでは枠 ID を渡さない。
@MainActor
@Observable
final class AdsGate {
    /// nil の間、画面は広告を出さない。
    var bannerUnitID: String? { allowsAds() ? preparedUnitID : nil }
    private var preparedUnitID: String?
    /// 同意を後から変えられるようにする義務がある地域だけ true。
    private(set) var showsPrivacyOptions = false

    @ObservationIgnored private let resolveUnitID: @MainActor () async -> String?
    @ObservationIgnored private var resolvedUnitID: String?
    @ObservationIgnored private let client: AdsConsentClient
    /// 広告オフに登録中か、まだ確かめ終わっていないときは false。その間は同意も追跡も聞かず、SDK も始めない。
    @ObservationIgnored private let allowsAds: @MainActor () -> Bool
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var hasStartedAds = false
    private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Ads")

    init(
        resolveUnitID: @escaping @MainActor () async -> String?,
        client: AdsConsentClient,
        allowsAds: @escaping @MainActor () -> Bool
    ) {
        self.resolveUnitID = resolveUnitID
        self.client = client
        self.allowsAds = allowsAds
    }

    var mayPrompt: Bool { !client.hasAnsweredTracking() }

    /// 確認の画面が割り込むのと、広告の枠が途中で開いて内容がずれるのを避けるため、割り込めない場面では途中でやめる。
    /// 割り込めるようになったら呼び直す。
    func prepare(canInterrupt: @MainActor () -> Bool) async {
        guard preparedUnitID == nil, !isPreparing, allowsAds() else { return }
        isPreparing = true
        defer { isPreparing = false }
        // 広告を出さない版では、同意も追跡も聞かない。
        if resolvedUnitID == nil { resolvedUnitID = await resolveUnitID() }
        guard resolvedUnitID != nil, allowsAds() else { return }
        do {
            try await client.updateConsentInfo()
            guard canInterrupt(), allowsAds() else { return }
            try await client.presentConsentFormIfRequired()
        } catch {
            // 圏外などで失敗しても、前回までの同意が残っていれば広告は出せる。出せないときは次に開いたときにやり直す。
            Self.logger.notice("Consent update failed: \(error.localizedDescription, privacy: .public)")
        }
        guard canInterrupt(), allowsAds() else { return }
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
        guard allowsAds(), client.canRequestAds(), needsTrackingAnswer else { return }
        await client.requestTracking()
    }

    private func applyConsent() {
        showsPrivacyOptions = client.requiresPrivacyOptions()
        // アプリが前面に無いと、追跡の確認は出ないまま終わる。答えが無いうちは始めず、次の機会に聞き直す。
        guard allowsAds(), client.canRequestAds(), !needsTrackingAnswer else {
            preparedUnitID = nil
            return
        }
        if !hasStartedAds {
            hasStartedAds = true
            client.startAds()
        }
        preparedUnitID = resolvedUnitID
    }
}

import Testing
@testable import Liftra

@MainActor
struct AdsGateTests {
    private struct Offline: Error {}

    @MainActor
    private final class Recorder {
        var calls: [String] = []
        var canRequestAds = true
        var hasAnsweredTracking = false
        var requiresPrivacyOptions = false
        var consentError: (any Error)?
        var onPrivacyOptions: () throws -> Void = {}

        var client: AdsConsentClient {
            AdsConsentClient(
                updateConsentInfo: {
                    self.calls.append("update")
                    if let error = self.consentError { throw error }
                },
                presentConsentFormIfRequired: { self.calls.append("form") },
                canRequestAds: { self.canRequestAds },
                requiresPrivacyOptions: { self.requiresPrivacyOptions },
                presentPrivacyOptions: { try self.onPrivacyOptions() },
                hasAnsweredTracking: { self.hasAnsweredTracking },
                requestTracking: {
                    self.calls.append("tracking")
                    self.hasAnsweredTracking = true
                },
                startAds: { self.calls.append("start") }
            )
        }
    }

    private let recorder = Recorder()

    private func makeGate(unitID: String? = "unit") -> AdsGate {
        AdsGate(unitID: unitID, client: recorder.client)
    }

    @Test func 同意と追跡の確認が済んでから広告を始める() async {
        let gate = makeGate()
        #expect(gate.bannerUnitID == nil)

        await gate.prepare()

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 追跡に答え済みなら二度と聞かない() async {
        recorder.hasAnsweredTracking = true
        let gate = makeGate()
        await gate.prepare()

        #expect(!gate.mayPrompt)
        #expect(recorder.calls == ["update", "form", "start"])
    }

    @Test func 広告を出さない設定なら何も聞かない() async {
        let gate = makeGate(unitID: nil)
        await gate.prepare()

        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 同意が無い間は追跡も聞かず広告も出さない() async {
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare()

        #expect(recorder.calls == ["update", "form"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 圏外で同意を確かめられなくても次に開いたときやり直せる() async {
        recorder.consentError = Offline()
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare()
        #expect(gate.bannerUnitID == nil)

        recorder.consentError = nil
        recorder.canRequestAds = true
        await gate.prepare()
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 圏外でも前回の同意が残っていれば広告を出す() async {
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.prepare()

        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 準備が済んだら何度呼んでも繰り返さない() async {
        let gate = makeGate()
        await gate.prepare()
        await gate.prepare()

        #expect(recorder.calls.filter { $0 == "start" }.count == 1)
    }

    @Test func 設定で同意を取り消したら広告を止める() async throws {
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.prepare()
        #expect(gate.showsPrivacyOptions)

        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds = false }
        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 義務の無い地域では設定の項目を出さない() async {
        let gate = makeGate()
        await gate.prepare()
        #expect(!gate.showsPrivacyOptions)
    }
}

import Foundation
import Testing
@testable import Liftra

@MainActor
struct AdsGateTests {
    private struct Offline: Error {}

    @MainActor
    private final class Recorder {
        var calls: [String] = []
        var allowsAds = true
        var canRequestAds = true
        var hasAnsweredTracking = false
        var allowsTrackingRequest = true
        var requiresPrivacyOptions = false
        var consentError: (any Error)?
        var onPrivacyOptions: () throws -> Void = {}
        var onTracking: @MainActor () async -> Bool = { true }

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
                allowsTrackingRequest: { self.allowsTrackingRequest },
                hasAnsweredTracking: { self.hasAnsweredTracking },
                requestTracking: {
                    self.calls.append("tracking")
                    self.hasAnsweredTracking = await self.onTracking()
                },
                startAds: { self.calls.append("start") }
            )
        }
    }

    private let recorder = Recorder()

    private func makeGate(unitID: String? = "unit") -> AdsGate {
        makeGate { unitID }
    }

    private func makeGate(resolveUnitID: @escaping @MainActor () async -> String?) -> AdsGate {
        AdsGate(resolveUnitID: resolveUnitID, client: recorder.client, allowsAds: { [recorder] in recorder.allowsAds })
    }

    @Test func 枠IDが決まってから同意を確かめる() async {
        let gate = makeGate { [recorder] in
            recorder.calls.append("resolve")
            return "unit"
        }
        #expect(recorder.calls.isEmpty)

        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls == ["resolve", "update", "form", "tracking", "start"])
    }

    @Test func 枠IDが決まらなければ次に開いたときに調べ直す() async {
        var unitID: String?
        let gate = makeGate { unitID }
        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)

        unitID = "unit"
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 一度決まった枠IDは調べ直さない() async {
        var resolveCount = 0
        let gate = makeGate {
            resolveCount += 1
            return "unit"
        }
        await gate.prepare(canInterrupt: { false })
        await gate.prepare(canInterrupt: { true })

        #expect(resolveCount == 1)
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 枠IDを調べている間に記録を始めたら割り込まない() async {
        var isRecording = false
        let gate = makeGate {
            isRecording = true
            return "unit"
        }
        await gate.prepare(canInterrupt: { !isRecording })

        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 枠IDを調べている最中にもう一度呼ばれても二重に始めない() async {
        var gate: AdsGate?
        var resolveCount = 0
        let target = makeGate {
            resolveCount += 1
            if resolveCount == 1 { await gate?.prepare(canInterrupt: { true }) }
            return "unit"
        }
        gate = target
        await target.prepare(canInterrupt: { true })

        #expect(resolveCount == 1)
        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test func 同意と追跡の確認が済んでから広告を始める() async {
        let gate = makeGate()
        #expect(gate.bannerUnitID == nil)

        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 追跡に答え済みなら二度と聞かない() async {
        recorder.hasAnsweredTracking = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(!gate.mayPrompt)
        #expect(recorder.calls == ["update", "form", "start"])
    }

    @Test func 広告を出さない設定なら何も聞かない() async {
        let gate = makeGate(unitID: nil)
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 同意が無い間は追跡も聞かず広告も出さない() async {
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 圏外で同意を確かめられなくても次に開いたときやり直せる() async {
        recorder.consentError = Offline()
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == nil)

        recorder.consentError = nil
        recorder.canRequestAds = true
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 圏外でも前回の同意が残っていれば広告を出す() async {
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 準備が済んだら何度呼んでも繰り返さない() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test func 設定で同意を取り消したら広告を止める() async throws {
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(gate.showsPrivacyOptions)

        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds = false }
        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 義務の無い地域では設定の項目を出さない() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(!gate.showsPrivacyOptions)
    }

    @Test func 同意を断った人にも後から変える手段を出す() async {
        recorder.canRequestAds = false
        recorder.requiresPrivacyOptions = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(gate.showsPrivacyOptions)
    }

    @Test func 断ったあと設定で同意したら追跡を確認してから広告を始める() async throws {
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds = true }
        try await gate.presentPrivacyOptions()
        #expect(recorder.calls == ["update", "form", "tracking", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 取り消したあとに同意し直しても広告の開始は一度だけ() async throws {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds.toggle() }

        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == nil)
        try await gate.presentPrivacyOptions()
        #expect(gate.bannerUnitID == "unit")
        #expect(recorder.calls.filter { $0 == "start" }.count == 1)
    }

    @Test func 設定の画面が失敗しても今の同意に合わせる() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        recorder.onPrivacyOptions = { [recorder] in
            recorder.canRequestAds = false
            throw Offline()
        }

        await #expect(throws: Offline.self) { try await gate.presentPrivacyOptions() }
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 追跡の確認が出ずに終わったら広告を始めず次に聞き直す() async {
        recorder.onTracking = { false }
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(gate.mayPrompt)
        #expect(gate.bannerUnitID == nil)

        recorder.onTracking = { true }
        await gate.prepare(canInterrupt: { true })
        #expect(!gate.mayPrompt)
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 記録中は確認を出さず終わってから聞く() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })
        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)

        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls == ["update", "update", "form", "tracking", "start"])
    }

    @Test func 確認が済んでいても記録中は枠を開かず終わってから始める() async {
        recorder.hasAnsweredTracking = true
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })
        #expect(gate.bannerUnitID == nil)

        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 圏外で同意を確かめられなくても記録中は割り込まない() async {
        recorder.consentError = Offline()
        let gate = makeGate()
        await gate.prepare(canInterrupt: { false })

        #expect(recorder.calls == ["update"])
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 確認の最中にもう一度呼ばれても二重に出さない() async {
        let gate = makeGate()
        var reentries = 0
        recorder.onTracking = {
            reentries += 1
            if reentries == 1 { await gate.prepare(canInterrupt: { true }) }
            return true
        }
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "tracking", "start"])
    }

    @Test func 同意を断った人には追跡を聞かずに広告を始める() async {
        recorder.allowsTrackingRequest = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls == ["update", "form", "start"])
        #expect(gate.bannerUnitID == "unit")
    }

    // MARK: - 広告オフの登録（Issue #120）

    @Test func 登録中か確かめ終わるまでは枠も同意も何も調べない() async {
        recorder.allowsAds = false
        let gate = makeGate { [recorder] in
            recorder.calls.append("resolve")
            return "unit"
        }
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls.isEmpty)
        #expect(gate.bannerUnitID == nil)
    }

    @Test func 広告が出ている途中で登録すると消え登録が切れると戻る() async {
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(gate.bannerUnitID == "unit")

        recorder.allowsAds = false
        #expect(gate.bannerUnitID == nil)

        recorder.allowsAds = true
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 枠を調べている間に登録したら同意を確かめない() async {
        let gate = makeGate { [recorder] in
            recorder.allowsAds = false
            return "unit"
        }
        await gate.prepare(canInterrupt: { true })

        #expect(recorder.calls.isEmpty)
    }

    @Test func 追跡の確認の間に登録したら広告を始めず登録が切れたら始める() async {
        recorder.onTracking = { [recorder] in
            recorder.allowsAds = false
            return true
        }
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls == ["update", "form", "tracking"])

        recorder.allowsAds = true
        await gate.prepare(canInterrupt: { true })
        #expect(recorder.calls.last == "start")
        #expect(gate.bannerUnitID == "unit")
    }

    @Test func 登録中に設定で同意し直しても追跡を聞かず広告を始めない() async throws {
        recorder.canRequestAds = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        recorder.allowsAds = false
        recorder.onPrivacyOptions = { [recorder] in recorder.canRequestAds = true }
        try await gate.presentPrivacyOptions()
        #expect(recorder.calls == ["update", "form"])
    }

    @Test func 断った人が設定で同意し直したら追跡を聞く() async throws {
        recorder.allowsTrackingRequest = false
        let gate = makeGate()
        await gate.prepare(canInterrupt: { true })

        recorder.onPrivacyOptions = { [recorder] in recorder.allowsTrackingRequest = true }
        try await gate.presentPrivacyOptions()
        #expect(recorder.calls == ["update", "form", "start", "tracking"])
        #expect(gate.bannerUnitID == "unit")
    }
}

struct TrackingEligibilityTests {
    @Test func 同意の要らない地域では追跡を聞ける() {
        #expect(TrackingEligibility.allowsRequest(gdprApplies: nil, purposeConsents: nil))
        #expect(TrackingEligibility.allowsRequest(gdprApplies: 0, purposeConsents: "0"))
    }

    @Test func 同意の要る地域では端末の情報の利用に同意した人にだけ聞ける() {
        #expect(TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: "10000000000"))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: "01111111111"))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: ""))
        #expect(!TrackingEligibility.allowsRequest(gdprApplies: 1, purposeConsents: nil))
    }

    @Test func 端末に残った同意の結果を読み取る() throws {
        let name = "TrackingEligibilityTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        defaults.set(1, forKey: "IABTCF_gdprApplies")
        defaults.set("00000000000", forKey: "IABTCF_PurposeConsents")
        #expect(!TrackingEligibility.allowsRequest(in: defaults))

        defaults.set("10000000000", forKey: "IABTCF_PurposeConsents")
        #expect(TrackingEligibility.allowsRequest(in: defaults))
    }
}

struct AdsPreparationTriggerTests {
    private func isReady(active: Bool = true, finished: Bool = true, recording: Bool = false, allowsAds: Bool = true) -> Bool {
        AdsPreparationTrigger(isActive: active, hasFinishedWorkout: finished, isRecording: recording, allowsAds: allowsAds).isReady
    }

    @Test func 最初のトレーニングを終えて前面にいるときに始める() {
        #expect(isReady())
    }

    @Test func 前面にいないときや最初のトレーニング前や記録中は始めない() {
        #expect(!isReady(active: false))
        #expect(!isReady(finished: false))
        #expect(!isReady(recording: true))
    }

    @Test func 広告オフに登録中か確かめ終わるまでは始めない() {
        #expect(!isReady(allowsAds: false))
    }
}

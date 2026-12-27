import Foundation
import Testing
@testable import Liftra

@MainActor
struct AdFreeStoreTests {
    private struct Offline: Error {}

    @MainActor
    private final class FakeAppStore {
        var isEntitled = false
        var offer: AdFreeOffer? = AdFreeOffer(name: "Ad-Free", displayPrice: "¥250")
        var offerError: (any Error)?
        var purchaseResult: Result<AdFreePurchaseOutcome, any Error> = .success(.purchased)
        var restoreError: (any Error)?
        var onReadEntitlement: @MainActor () async -> Void = {}
        var onPurchase: @MainActor () async -> Void = {}
        var purchaseCount = 0
        var restoreCount = 0
        let updates = AsyncStream<Void>.makeStream()

        var client: AdFreeStoreClient {
            AdFreeStoreClient(
                isEntitled: {
                    let answer = self.isEntitled
                    await self.onReadEntitlement()
                    return answer
                },
                entitlementUpdates: { self.updates.stream },
                loadOffer: {
                    if let error = self.offerError { throw error }
                    return self.offer
                },
                purchase: { _ in
                    self.purchaseCount += 1
                    await self.onPurchase()
                    return try self.purchaseResult.get()
                },
                syncPurchases: {
                    self.restoreCount += 1
                    if let error = self.restoreError { throw error }
                }
            )
        }
    }

    private let appStore = FakeAppStore()
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: "AdFreeStoreTests-\(UUID().uuidString)")!
    }

    private func makeStore() -> AdFreeStore {
        AdFreeStore(client: appStore.client, defaults: defaults)
    }

    private func purchase(_ store: AdFreeStore) async -> AdFreePurchaseOutcome {
        await store.purchase(using: { _ in throw Offline() })
    }

    // MARK: - 起動

    @Test func 初めての起動では確かめ終わるまで広告を出してよいと言わない() async {
        let store = makeStore()
        #expect(store.status == .unknown)
        #expect(!store.allowsAds)
        #expect(!store.isAdFree)

        await store.refresh()
        #expect(store.status == .notSubscribed)
        #expect(store.allowsAds)
    }

    @Test func 登録中と分かれば次の起動は最初から広告なしで始まる() async {
        appStore.isEntitled = true
        await makeStore().refresh()

        #expect(makeStore().status == .subscribed)
    }

    @Test func 覚えていた登録が切れていたら広告ありに戻し次の起動にも残さない() async {
        appStore.isEntitled = true
        await makeStore().refresh()

        appStore.isEntitled = false
        let store = makeStore()
        #expect(store.isAdFree)
        await store.refresh()

        #expect(store.status == .notSubscribed)
        #expect(!makeStore().isAdFree)
    }

    @Test func 承認や更新や返金が届いたら読み直す() async {
        let store = makeStore()
        let observation = Task { await store.observeUpdates() }
        defer { observation.cancel() }

        appStore.isEntitled = true
        appStore.updates.continuation.yield()
        await waitUntil { store.status == .subscribed }
        #expect(store.status == .subscribed)

        appStore.isEntitled = false
        appStore.updates.continuation.yield()
        await waitUntil { store.status == .notSubscribed }
        #expect(store.status == .notSubscribed)
    }

    @Test func 重なった確認は後から始めた答えを使う() async {
        let store = makeStore()
        appStore.onReadEntitlement = { [appStore] in
            appStore.onReadEntitlement = {}
            appStore.isEntitled = true
            await store.refresh()
        }
        await store.refresh()

        #expect(store.status == .subscribed)
        #expect(makeStore().isAdFree)
    }

    @Test func 取り消された確認の答えは使わない() async {
        appStore.isEntitled = true
        await makeStore().refresh()
        appStore.isEntitled = false
        let store = makeStore()
        appStore.onReadEntitlement = { withUnsafeCurrentTask { $0?.cancel() } }
        await Task { await store.refresh() }.value

        #expect(store.status == .subscribed)
        #expect(makeStore().isAdFree)
    }

    // MARK: - 商品情報

    @Test func 価格はStoreKitの表示用の文字をそのまま持つ() async {
        let store = makeStore()
        #expect(store.offerState == .loading)

        await store.loadOffer()
        #expect(store.offerState == .available(AdFreeOffer(name: "Ad-Free", displayPrice: "¥250")))
    }

    @Test func 商品が無いときと取得に失敗したときは取れないと示しやり直せる() async {
        appStore.offer = nil
        let store = makeStore()
        await store.loadOffer()
        #expect(store.offerState == .unavailable)

        appStore.offerError = Offline()
        await store.loadOffer()
        #expect(store.offerState == .unavailable)

        appStore.offerError = nil
        appStore.offer = AdFreeOffer(name: "Ad-Free", displayPrice: "$1.99")
        await store.retryLoadingOffer()
        #expect(store.offer?.displayPrice == "$1.99")
    }

    @Test func 一度取れた価格は読み直しに失敗しても消さない() async {
        let store = makeStore()
        await store.loadOffer()
        appStore.offerError = Offline()
        await store.loadOffer()

        #expect(store.offer?.displayPrice == "¥250")
    }

    // MARK: - 購入

    @Test func 購入するとすぐ広告なしになり次の起動でも続く() async {
        let store = makeStore()
        await store.refresh()

        #expect(await purchase(store) == .purchased)
        #expect(store.status == .subscribed)
        #expect(!store.isBusy)
        #expect(makeStore().isAdFree)
    }

    @Test(arguments: [AdFreePurchaseOutcome.cancelled, .pending, .notAllowed, .failed])
    func 購入が成立しなければ広告はそのまま(outcome: AdFreePurchaseOutcome) async {
        appStore.purchaseResult = .success(outcome)
        let store = makeStore()
        await store.refresh()

        #expect(await purchase(store) == outcome)
        #expect(store.status == .notSubscribed)
        #expect(!store.isBusy)
        #expect(!makeStore().isAdFree)
    }

    @Test func 購入でエラーが起きたら失敗として返し次はやり直せる() async {
        appStore.purchaseResult = .failure(Offline())
        let store = makeStore()
        #expect(await purchase(store) == .failed)

        appStore.purchaseResult = .success(.purchased)
        #expect(await purchase(store) == .purchased)
    }

    @Test func 購入の途中でもう一度押しても二重に買わない() async {
        let store = makeStore()
        var second: AdFreePurchaseOutcome?
        appStore.onPurchase = { [appStore] in
            appStore.onPurchase = {}
            #expect(store.isBusy)
            second = await store.purchase(using: { _ in throw Offline() })
        }

        #expect(await purchase(store) == .purchased)
        #expect(second == .cancelled)
        #expect(appStore.purchaseCount == 1)
    }

    @Test func 購入の前に始めた確認が後から終わっても登録中のまま() async {
        let store = makeStore()
        appStore.onReadEntitlement = { [appStore] in
            appStore.onReadEntitlement = {}
            _ = await store.purchase(using: { _ in throw Offline() })
        }
        await store.refresh()

        #expect(store.status == .subscribed)
        #expect(makeStore().isAdFree)
    }

    // MARK: - 復元

    @Test func 復元で登録が見つかれば広告なしになる() async {
        appStore.isEntitled = true
        let store = makeStore()

        #expect(await store.restore() == .restored)
        #expect(store.isAdFree)
        #expect(appStore.restoreCount == 1)
    }

    @Test func 復元するものが無ければそう伝える() async {
        let store = makeStore()
        #expect(await store.restore() == .nothingToRestore)
        #expect(store.status == .notSubscribed)
    }

    @Test func 復元の確認の間に登録が成立したら古い答えで上書きしない() async {
        let store = makeStore()
        appStore.onReadEntitlement = { [appStore] in
            appStore.onReadEntitlement = {}
            appStore.isEntitled = true
            await store.refresh()
        }

        #expect(await store.restore() == .restored)
        #expect(makeStore().isAdFree)
    }

    @Test func 購入の途中では復元を始めない() async {
        let store = makeStore()
        var restored: AdFreeRestoreOutcome?
        appStore.onPurchase = {
            #expect(store.activity == .purchasing)
            restored = await store.restore()
        }

        #expect(await purchase(store) == .purchased)
        #expect(restored == .cancelled)
        #expect(appStore.restoreCount == 0)
    }

    @Test func 復元のサインインをやめたときと失敗したときを分ける() async {
        let store = makeStore()
        appStore.restoreError = CancellationError()
        #expect(await store.restore() == .cancelled)

        appStore.restoreError = Offline()
        #expect(await store.restore() == .failed)
        #expect(!store.isBusy)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

struct AdFreeNoticeTests {
    @Test func 成立したときとやめたときは何も出さない() {
        #expect(AdFreePurchaseOutcome.purchased.notice == nil)
        #expect(AdFreePurchaseOutcome.cancelled.notice == nil)
        #expect(AdFreeRestoreOutcome.cancelled.notice == nil)
    }

    @Test(arguments: [AdFreePurchaseOutcome.pending, .notAllowed, .failed])
    func 成立しなかった購入は理由を知らせる(outcome: AdFreePurchaseOutcome) {
        #expect(outcome.notice != nil)
    }

    @Test(arguments: [AdFreeRestoreOutcome.restored, .nothingToRestore, .failed])
    func 復元の結果を知らせる(outcome: AdFreeRestoreOutcome) {
        #expect(outcome.notice != nil)
    }
}

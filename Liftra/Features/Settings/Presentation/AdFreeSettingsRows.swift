import StoreKit
import SwiftUI

/// 広告オフの行から開く画面。`Form` の行は画面の外で消えることがあるため、行ではなく `Form` 全体に付ける。
struct AdFreePresentation {
    var isShowingPaywall = false
    var isManagingSubscription = false
    var notice: AdFreeNotice?
}

/// 設定画面の「広告」の区画に置く、広告オフの入口と復元（Issue #120）。
struct AdFreeSettingsRows: View {
    let store: AdFreeStore
    @Binding var presentation: AdFreePresentation

    var body: some View {
        statusRow
            .foregroundStyle(.primary)
        Button {
            Task { presentation.notice = await store.restore().notice }
        } label: {
            // 中身が空の LabeledContent は VoiceOver で名前が読まれないので、使わない。
            HStack {
                Text("Restore Purchases")
                Spacer()
                if store.activity == .restoring { ProgressView() }
            }
        }
        .foregroundStyle(.primary)
        .disabled(store.isBusy)
    }

    @ViewBuilder private var statusRow: some View {
        if store.isAdFree {
            Button("Ads Off: Subscribed") { presentation.isManagingSubscription = true }
                .accessibilityHint(Text("Opens your App Store subscriptions"))
        } else {
            Button { presentation.isShowingPaywall = true } label: {
                if let offer = store.offer {
                    LabeledContent("Remove Ads") { Text("\(offer.displayPrice) / month") }
                } else {
                    Text("Remove Ads")
                }
            }
            .disabled(store.isBusy)
        }
    }
}

extension View {
    func adFreePresentation(_ presentation: Binding<AdFreePresentation>, store: AdFreeStore?) -> some View {
        task { await store?.loadOffer() }
            .sheet(isPresented: presentation.isShowingPaywall) {
                if let store { AdFreePaywallView(store: store) }
            }
            .manageSubscriptionsSheet(isPresented: presentation.isManagingSubscription)
            .adFreeNotice(presentation.notice)
    }
}

import StoreKit
import SwiftUI

/// 広告オフの月額サブスクリプションの購入画面（Issue #120）。
struct AdFreePaywallView: View {
    let store: AdFreeStore
    @Environment(\.purchase) private var purchase
    @Environment(\.dismiss) private var dismiss
    @State private var notice: AdFreeNotice?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    introduction
                    offerSection
                    restoreButton
                    if let offer = store.offer { terms(offer) }
                    links
                }
                .padding(Spacing.l)
            }
            .background(Color.liftraBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .disabled(store.activity == .purchasing)
                }
            }
        }
        .tint(Color.liftraInk)
        // 閉じたあとに Apple の確認画面だけが出たり、結果の知らせが消えたりするのを防ぐ。
        .interactiveDismissDisabled(store.activity == .purchasing)
        .task { await store.loadOffer() }
        // 承認待ちだった購入が、画面を開いている間に成立することもある。
        .onChange(of: store.isAdFree) { _, isAdFree in
            if isAdFree { dismiss() }
        }
        .adFreeNotice($notice)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("No ads. Just your training.")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Removes every ad from Home, Menu, History, Analytics, and the workout screen.")
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var offerSection: some View {
        switch store.offerState {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: Layout.primaryButtonHeight)
        case .unavailable:
            unavailableCard
        case .available(let offer):
            priceCard(offer)
            subscribeButton(offer)
        }
    }

    private func priceCard(_ offer: AdFreeOffer) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("\(offer.displayPrice) / month")
                .font(.liftraNumber(.title, weight: .bold))
            Text("Cancel anytime")
                .font(.subheadline)
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .liftraCard()
        .accessibilityElement(children: .combine)
    }

    private func subscribeButton(_ offer: AdFreeOffer) -> some View {
        Button {
            Task { notice = await store.purchase(using: { try await purchase($0) }).notice }
        } label: {
            HStack(spacing: Spacing.s) {
                if store.activity == .purchasing { ProgressView().tint(Color.liftraOnVoice) }
                Text("Subscribe for \(offer.displayPrice) / month")
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
        }
        .buttonStyle(.liftraPrimary)
        .disabled(store.isBusy)
    }

    private func terms(_ offer: AdFreeOffer) -> some View {
        Text("\(offer.name) is a monthly auto-renewing subscription. Payment is charged to your Apple Account when you confirm, and it renews every month unless you cancel at least 24 hours before the renewal date. To cancel, open the Settings app, tap your name, then Subscriptions.")
            .font(.footnote)
            .foregroundStyle(Color.liftraSecondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var unavailableCard: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("The subscription isn't available right now. Check your connection and try again.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Try Again") { Task { await store.retryLoadingOffer() } }
                .buttonStyle(.liftraInk)
        }
        .liftraCard()
    }

    private var restoreButton: some View {
        Button {
            Task {
                let outcome = await store.restore()
                // 見つかったときは画面を閉じ、設定画面が登録中に変わって伝わる。
                if outcome != .restored { notice = outcome.notice }
            }
        } label: {
            HStack(spacing: Spacing.s) {
                if store.activity == .restoring { ProgressView() }
                Text("Restore Purchases")
            }
            .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
            .contentShape(.rect)
        }
        .disabled(store.isBusy)
    }

    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xl) { linkItems }
            VStack(spacing: Spacing.s) { linkItems }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var linkItems: some View {
        link("Terms of Use", destination: SupportSite.termsOfUse)
        link("Privacy Policy", destination: SupportSite.privacyPolicy(languageCode: AppLanguage.displayedCode))
    }

    private func link(_ title: LocalizedStringKey, destination: URL) -> some View {
        Link(destination: destination) {
            Text(title)
                .underline()
                .frame(minHeight: Layout.minTapTarget)
                .contentShape(.rect)
        }
        .accessibilityHint(Text("Opens in your browser"))
    }
}

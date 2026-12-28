import SwiftUI
import UIKit

struct SettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AdsGate.self) private var adsGate: AdsGate?
    @Environment(AdFreeStore.self) private var adFreeStore: AdFreeStore?
    @State private var adFreePresentation = AdFreePresentation()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Rest Timer", isOn: Binding(
                        get: { viewModel.isRestTimerEnabled },
                        set: { isEnabled in Task { await viewModel.setRestTimerEnabled(isEnabled) } }
                    ))
                } header: {
                    Text("Workout")
                } footer: {
                    Text("When on, a rest timer starts each time you log a set, and you're notified when it ends.")
                }

                if viewModel.isHealthAvailable {
                    Section {
                        Toggle("Save Workouts to Apple Health", isOn: Binding(
                            get: { viewModel.isHealthExportEnabled },
                            set: { isEnabled in Task { await viewModel.setHealthExportEnabled(isEnabled) } }
                        ))
                    } header: {
                        Text("Apple Health")
                    } footer: {
                        if viewModel.isHealthExportDenied {
                            Text("Liftra isn't allowed to save workouts. In the Health app, open your profile, then Apps under Privacy > Liftra, turn on Workouts, and try again.")
                        } else {
                            Text("When on, each finished workout is saved to the Health app as Strength Training.")
                        }
                    }
                }

                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Appearance")
                }

                Section {
                    Button(action: openAppSettings) {
                        LabeledContent("Language", value: Self.currentLanguageName)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityHint(Text("Opens the Settings app"))
                } header: {
                    Text("Language")
                } footer: {
                    Text("Choose a language in Settings > Apps > Liftra > Language. Liftra restarts in the new language.")
                }

                adsSection

                Section {
                    siteLink("Privacy Policy", destination: SupportSite.privacyPolicy(languageCode: AppLanguage.displayedCode))
                    siteLink("Support", destination: SupportSite.support)
                } header: {
                    Text("About")
                }
            }
            .task { await viewModel.load() }
            // ヘルスケアで許可を変えて戻ってきたときに、スイッチと案内を合わせ直す。
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await viewModel.load() }
            }
            // スイッチが黙ってオフに戻るだけだと、VoiceOver では理由が伝わらない。
            .onChange(of: viewModel.isHealthExportDenied) { _, isDenied in
                guard isDenied else { return }
                AccessibilityNotification.Announcement(
                    String(localized: "Couldn't turn on. Liftra isn't allowed to save workouts.")
                ).post()
            }
            .errorAlert($viewModel.errorMessage)
            .adFreePresentation($adFreePresentation, store: adFreeStore)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var showsAdPrivacyOptions: Bool { adsGate?.showsPrivacyOptions ?? false }

    @ViewBuilder private var adsSection: some View {
        if adFreeStore != nil || showsAdPrivacyOptions {
            Section {
                if let adFreeStore { AdFreeSettingsRows(store: adFreeStore, presentation: $adFreePresentation) }
                if let adsGate, showsAdPrivacyOptions {
                    Button("Ad Privacy Settings") { Task { await showAdPrivacyOptions(adsGate) } }
                        .foregroundStyle(.primary)
                }
            } header: {
                Text("Ads")
            } footer: {
                if showsAdPrivacyOptions { Text("Change how your data is used for ads.") }
            }
        }
    }

    private func siteLink(_ title: LocalizedStringKey, destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .accessibilityHint(Text("Opens in your browser"))
    }

    /// 言語名はその言語自身で書く。読めない言語になっていても戻し方が分かるようにするため。
    private static var currentLanguageName: String {
        let code = AppLanguage.displayedCode
        return Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    }

    private func showAdPrivacyOptions(_ adsGate: AdsGate) async {
        do {
            try await adsGate.presentPrivacyOptions()
        } catch {
            viewModel.errorMessage = "Couldn't open ad privacy settings. Please try again."
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

import SwiftUI
import UIKit

struct SettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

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
            }
            .task { await viewModel.load() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// 言語名はその言語自身で書く。読めない言語になっていても戻し方が分かるようにするため。
    private static var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

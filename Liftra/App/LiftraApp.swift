import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    private let provider: DependencyProvider

    init() {
        #if DEBUG
        let provider = DemoData.provider(forLaunchScenario: UserDefaults.standard.string(forKey: DemoData.launchKey))
            ?? DependencyProvider.live()
        #else
        let provider = DependencyProvider.live()
        #endif
        self.provider = provider
        // Siri はアプリを画面なしで起動して Intent を実行する。そのときも init は通るので、ここで登録する。
        AppDependencyManager.shared.add(dependency: provider)
    }

    var body: some Scene {
        WindowGroup {
            switch provider.result {
            case .success(let dependencies):
                RootView(dependencies: dependencies) {
                    LiftraShortcuts.updateAppShortcutParameters()
                }
                .tint(.accentColor)
            case .failure:
                StoreUnavailableView()
            }
        }
    }
}

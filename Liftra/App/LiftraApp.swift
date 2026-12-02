import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    private let provider: DependencyProvider
    private let isDemo: Bool

    init() {
        #if DEBUG
        let demo = DemoData.provider(forLaunchScenario: UserDefaults.standard.string(forKey: DemoData.launchKey))
        let provider = demo ?? DependencyProvider.live()
        isDemo = demo != nil
        #else
        let provider = DependencyProvider.live()
        isDemo = false
        #endif
        self.provider = provider
        // Siri はアプリを画面なしで起動して Intent を実行する。そのときも init は通るので、ここで登録する。
        AppDependencyManager.shared.add(dependency: provider)
    }

    var body: some Scene {
        WindowGroup {
            switch provider.result {
            case .success(let dependencies):
                RootView(dependencies: dependencies, requestsNotificationPermission: !isDemo) {
                    LiftraShortcuts.updateAppShortcutParameters()
                }
                .tint(.accentColor)
            case .failure:
                StoreUnavailableView()
            }
        }
    }
}

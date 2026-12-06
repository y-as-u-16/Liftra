import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel: Identifiable {
    private(set) var isRestTimerEnabled = RestTimerSetting.isEnabledByDefault
    private(set) var isHealthExportEnabled = HealthExportSetting.isEnabledByDefault
    private(set) var isHealthAvailable = false
    /// オンにしようとしたが書き込みを許されなかった。設定アプリでの直し方を出す。
    private(set) var isHealthExportDenied = false
    var errorMessage: LocalizedStringResource?
    @ObservationIgnored private var hasChangedRestTimer = false
    @ObservationIgnored private var hasChangedHealthExport = false

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func load() async {
        // 前面に戻るたびに読み直すので、前回の切り替えの印は消す。読み込み中に切り替えたら、そちらを優先する。
        hasChangedRestTimer = false
        hasChangedHealthExport = false
        let savedRestTimer = await dependencies.getRestTimerEnabled.execute()
        let healthStatus = await dependencies.getHealthAccessStatus.execute()
        let savedHealthExport = await dependencies.getHealthExportEnabled.execute()
        isHealthAvailable = healthStatus != .unavailable
        if !hasChangedRestTimer { isRestTimerEnabled = savedRestTimer }
        if !hasChangedHealthExport { isHealthExportEnabled = savedHealthExport }
    }

    func setRestTimerEnabled(_ isEnabled: Bool) async {
        hasChangedRestTimer = true
        isRestTimerEnabled = isEnabled
        await dependencies.setRestTimerEnabled.execute(isEnabled)
    }

    func setHealthExportEnabled(_ isEnabled: Bool) async {
        hasChangedHealthExport = true
        isHealthExportEnabled = isEnabled
        do {
            let saved = try await dependencies.setHealthExportEnabled.execute(isEnabled)
            isHealthExportEnabled = saved
            isHealthExportDenied = isEnabled && !saved
        } catch {
            isHealthExportEnabled = false
            isHealthExportDenied = false
            errorMessage = "Couldn't connect to Apple Health. Please try again."
        }
    }
}

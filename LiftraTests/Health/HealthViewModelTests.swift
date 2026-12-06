import Foundation
import Testing
@testable import Liftra

/// 分析の体重・体脂肪率の枠と、設定のヘルスケア保存スイッチ（Issue #65）。
@MainActor
struct HealthViewModelTests {
    private static let sample = BodyComposition(
        weightKg: BodyMeasurement(value: 72.4, measuredAt: Date(timeIntervalSince1970: 1_000_000)),
        bodyFatRatio: nil
    )

    private func makeDependencies(health: InMemoryHealthDataRepository) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            health: health,
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    @Test func ヘルスケアが無い端末では体組成の枠を出さない() async throws {
        let viewModel = AnalyticsViewModel(
            dependencies: try makeDependencies(health: InMemoryHealthDataRepository(status: .unavailable))
        )

        await viewModel.loadBodyComposition()

        #expect(viewModel.bodyComposition == .hidden)
    }

    @Test func 未連携なら連携を促し連携したら値を出す() async throws {
        let health = InMemoryHealthDataRepository(composition: Self.sample)
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies(health: health))

        await viewModel.loadBodyComposition()
        #expect(viewModel.bodyComposition == .needsAccess)

        await viewModel.connectHealth()
        #expect(viewModel.bodyComposition == .loaded(Self.sample))
        #expect(health.requestCount == 1)
    }

    @Test func 連携に失敗したら知らせて連携の案内を残す() async throws {
        let health = InMemoryHealthDataRepository()
        health.failRequests(with: HealthTestError())
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies(health: health))

        await viewModel.connectHealth()

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.bodyComposition == .needsAccess)
    }

    @Test func ヘルスケアが無い端末では設定にスイッチを出さない() async throws {
        let viewModel = SettingsViewModel(
            dependencies: try makeDependencies(health: InMemoryHealthDataRepository(status: .unavailable))
        )

        await viewModel.load()

        #expect(viewModel.isHealthAvailable == false)
    }

    @Test func 書き込みを拒否されたらスイッチを戻して直し方を出す() async throws {
        let viewModel = SettingsViewModel(
            dependencies: try makeDependencies(health: InMemoryHealthDataRepository(grantsSave: false))
        )
        await viewModel.load()

        await viewModel.setHealthExportEnabled(true)

        #expect(viewModel.isHealthAvailable)
        #expect(viewModel.isHealthExportEnabled == false)
        #expect(viewModel.isHealthExportDenied)
    }

    @Test func 初めて読めなかったら枠だけ出しエラーにはしない() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, composition: Self.sample)
        health.failReads(with: HealthTestError())
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies(health: health))

        await viewModel.loadBodyComposition()

        #expect(viewModel.bodyComposition == .loaded(.empty))
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 読み直しに失敗しても出ていた値は消さない() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, composition: Self.sample)
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies(health: health))
        await viewModel.loadBodyComposition()

        health.failReads(with: CancellationError())
        await viewModel.loadBodyComposition()

        #expect(viewModel.bodyComposition == .loaded(Self.sample))
    }

    @Test func ヘルスケアで値が変わったら読み直しで反映する() async throws {
        let health = InMemoryHealthDataRepository(status: .requested, composition: Self.sample)
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies(health: health))
        await viewModel.loadBodyComposition()
        let updated = BodyComposition(
            weightKg: BodyMeasurement(value: 71.0, measuredAt: Date(timeIntervalSince1970: 2_000_000)),
            bodyFatRatio: nil
        )

        health.setComposition(updated)
        await viewModel.loadBodyComposition()

        #expect(viewModel.bodyComposition == .loaded(updated))
    }

    @Test func 分析で保存を断った後に設定でオンにしても許可の画面は出ず直し方を出す() async throws {
        let health = InMemoryHealthDataRepository(grantsSave: false)
        let dependencies = try makeDependencies(health: health)
        await AnalyticsViewModel(dependencies: dependencies).connectHealth()
        let settings = SettingsViewModel(dependencies: dependencies)

        await settings.setHealthExportEnabled(true)

        #expect(settings.isHealthExportEnabled == false)
        #expect(settings.isHealthExportDenied)
    }

    @Test func 断られた後にオフに戻すと直し方の案内を消す() async throws {
        let viewModel = SettingsViewModel(
            dependencies: try makeDependencies(health: InMemoryHealthDataRepository(grantsSave: false))
        )
        await viewModel.setHealthExportEnabled(true)

        await viewModel.setHealthExportEnabled(false)

        #expect(viewModel.isHealthExportEnabled == false)
        #expect(viewModel.isHealthExportDenied == false)
    }

    @Test func 設定で許可の画面を出せなければ知らせてオフに戻す() async throws {
        let health = InMemoryHealthDataRepository()
        health.failRequests(with: HealthTestError())
        let viewModel = SettingsViewModel(dependencies: try makeDependencies(health: health))

        await viewModel.setHealthExportEnabled(true)

        #expect(viewModel.isHealthExportEnabled == false)
        #expect(viewModel.isHealthExportDenied == false)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func ヘルスケアで取り消されたら読み直したときスイッチをオフにする() async throws {
        let health = InMemoryHealthDataRepository()
        let viewModel = SettingsViewModel(dependencies: try makeDependencies(health: health))
        await viewModel.setHealthExportEnabled(true)
        #expect(viewModel.isHealthExportEnabled)

        health.revokeSave()
        await viewModel.load()

        #expect(viewModel.isHealthExportEnabled == false)
    }

    @Test func 許可されたらスイッチはオンのまま() async throws {
        let viewModel = SettingsViewModel(dependencies: try makeDependencies(health: InMemoryHealthDataRepository()))

        await viewModel.setHealthExportEnabled(true)

        #expect(viewModel.isHealthExportEnabled)
        #expect(viewModel.isHealthExportDenied == false)
    }
}

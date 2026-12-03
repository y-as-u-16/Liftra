import Foundation
import Testing
@testable import Liftra

struct DependencyProviderTests {
    private var failed: DependencyProvider {
        DependencyProvider(result: .failure(StoreUnavailableError(underlying: CocoaError(.fileReadCorruptFile))))
    }

    @Test func ストアを開けないときは依存の取り出しで失敗を返す() {
        #expect(throws: StoreUnavailableError.self) {
            try failed.dependencies()
        }
    }

    @Test func Siriにはストアを開けないことを読み上げる() async {
        do {
            _ = try await runIntent(failed) { _ in 0 }
            Issue.record("失敗するはず")
        } catch let failure as IntentFailure {
            #expect(failure.localizedStringResource.key == ErrorMessages.storeUnavailable.key)
        } catch {
            Issue.record("IntentFailure ではない: \(error)")
        }
    }

    @Test func Domainのエラーはその文言でSiriに伝える() async {
        let provider = DependencyProvider(
            result: .success(AppDependencies(container: try! LiftraModelContainer.make(inMemory: true), goals: InMemoryTrainingGoalRepository()))
        )

        do {
            _ = try await runIntent(provider) { dependencies in try await dependencies.undoLastSet.execute() }
            Issue.record("失敗するはず")
        } catch let failure as IntentFailure {
            #expect(failure.localizedStringResource.key == WorkoutError.noSetToUndo.localizedStringResource.key)
        } catch {
            Issue.record("IntentFailure ではない: \(error)")
        }
    }
}

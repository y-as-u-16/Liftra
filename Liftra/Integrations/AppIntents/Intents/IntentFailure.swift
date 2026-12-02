import Foundation

/// Intent から投げるエラー。Siri は CustomLocalizedStringResourceConvertible の文言を読み上げる。
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let localizedStringResource: LocalizedStringResource

    init(_ error: any Error) {
        localizedStringResource = ErrorMessages.message(for: error)
    }
}

/// 依存を取り出して処理を実行し、失敗を Siri が読み上げられる形に変える。
func runIntent<T>(
    _ provider: DependencyProvider,
    _ operation: (AppDependencies) async throws -> T
) async throws -> T {
    do {
        return try await operation(try provider.dependencies())
    } catch {
        throw IntentFailure(error)
    }
}

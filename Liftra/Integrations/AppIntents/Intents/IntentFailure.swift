import Foundation

/// Intent から投げるエラー。Siri は CustomLocalizedStringResourceConvertible の文言を読み上げる。
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let localizedStringResource: LocalizedStringResource

    init(_ error: any Error) {
        localizedStringResource = ErrorMessages.message(for: error)
    }
}

func runIntent<T>(_ operation: () async throws -> T) async throws -> T {
    do {
        return try await operation()
    } catch {
        throw IntentFailure(error)
    }
}

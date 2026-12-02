import Foundation

// Domain のエラーは文言を持たない（ARCHITECTURE.md #5）。利用者向けの文言はここで一元的に与える。
// CustomLocalizedStringResourceConvertible に準拠させると、Siri がこの文言を読み上げる。

extension WorkoutError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidWeight:
            "Weight must be between 0 and 1,000 kg."
        case .invalidReps:
            "Reps must be between 1 and 999."
        case .exerciseNotFound:
            "Couldn't find that exercise."
        case .noPreviousSet:
            "There are no sets yet. Log a set with an exercise name first."
        }
    }
}

extension ExerciseError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .emptyName:
            "Enter an exercise name."
        case .nameTooLong:
            "Exercise names can be up to 40 characters."
        case .duplicate(let existingName):
            "“\(existingName)” is already in your exercises."
        }
    }
}

enum ErrorMessages {
    static let unexpected: LocalizedStringResource = "Something went wrong. Please try again."

    // SwiftData などのエラーは内部表現をそのまま含むため、Domain のエラー以外は固定文言にする。
    static func message(for error: any Error) -> LocalizedStringResource {
        switch error {
        case let error as WorkoutError: error.localizedStringResource
        case let error as ExerciseError: error.localizedStringResource
        default: unexpected
        }
    }
}

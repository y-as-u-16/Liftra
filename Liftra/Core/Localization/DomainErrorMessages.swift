import Foundation

// Domain のエラーは文言を持たない（ARCHITECTURE.md #3）。利用者向けの文言はここで一元的に与える。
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
        case .setNotFound:
            "Couldn't find that set. It may have been changed elsewhere."
        case .workoutAlreadyInProgress:
            "A workout is already in progress."
        case .noActiveWorkout:
            "No workout is in progress."
        case .workoutEnded:
            "That workout has already ended, so it wasn't changed."
        case .noCurrentExercise:
            "No exercise selected yet. Log a set with an exercise name first."
        case .noSetToUndo:
            "There's no set to undo in this workout."
        case .noPreviousSet:
            "There are no sets to repeat yet."
        case .noRestTimer:
            "You're not resting right now."
        case .workoutNotFound:
            "Couldn't find that workout. It may have been deleted."
        case .invalidRestSeconds:
            "Rest must be between 1 second and 60 minutes."
        case .exerciseHasLoggedSets:
            "This exercise has logged sets, so it can't be swapped. Add the other exercise instead."
        case .exerciseAlreadyAdded:
            "That exercise is already in this workout."
        case .anotherWorkoutInProgress:
            "Another workout is in progress, so you can't continue this one."
        case .workoutNotResumable:
            "You can only continue your latest workout, within 12 hours of finishing it."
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

extension RoutineError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .emptyName:
            "Enter a name for this day."
        case .nameTooLong:
            "Day names can be up to 30 characters."
        case .invalidSetCount:
            "Sets must be between 1 and 20."
        case .invalidTargetReps:
            "Target reps must be between 1 and 50."
        case .invalidRestSeconds:
            "Rest must be between 1 second and 60 minutes."
        case .routineNotFound:
            "Couldn't find that day in your split."
        }
    }
}

extension StoreUnavailableError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        ErrorMessages.storeUnavailable
    }
}

enum ErrorMessages {
    static let unexpected: LocalizedStringResource = "Something went wrong. Please try again."
    static let storeUnavailable: LocalizedStringResource = "Couldn't open your workout data. Please restart Liftra."

    // SwiftData などのエラーは内部表現をそのまま含むため、アプリが定義したエラー以外は固定文言にする。
    static func message(for error: any Error) -> LocalizedStringResource {
        switch error {
        case let error as WorkoutError: error.localizedStringResource
        case let error as ExerciseError: error.localizedStringResource
        case let error as RoutineError: error.localizedStringResource
        case let error as StoreUnavailableError: error.localizedStringResource
        default: unexpected
        }
    }
}

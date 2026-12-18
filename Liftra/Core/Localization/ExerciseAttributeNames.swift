import Foundation

extension MuscleGroup {
    var displayName: LocalizedStringResource {
        switch self {
        case .chest: "Chest"
        case .back: "Back"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .core: "Core"
        case .quadriceps: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .adductors: "Adductors"
        case .calves: "Calves"
        case .fullBody: "Full Body"
        case .other: "Other"
        }
    }
}

extension BodyRegion {
    var displayName: LocalizedStringResource {
        switch self {
        case .upper: "Upper Body"
        case .lower: "Lower Body"
        }
    }
}

extension Muscle {
    var displayName: LocalizedStringResource {
        switch self {
        case .upperChest: "Upper Chest"
        case .midChest: "Mid Chest"
        case .lowerChest: "Lower Chest"
        case .traps: "Traps"
        case .lats: "Lats"
        case .lowerBack: "Lower Back"
        case .frontDelts: "Front Delts"
        case .sideDelts: "Side Delts"
        case .rearDelts: "Rear Delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .quadriceps: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .adductors: "Adductors"
        case .calves: "Calves"
        }
    }
}

extension Equipment {
    var displayName: LocalizedStringResource {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .machine: "Machine"
        case .cable: "Cable"
        case .bodyweight: "Bodyweight"
        case .kettlebell: "Kettlebell"
        case .other: "Other"
        }
    }
}

extension MuscleEmphasis {
    var displayName: LocalizedStringResource {
        switch self {
        case .high: "Major"
        case .medium: "Moderate"
        case .low: "Minor"
        }
    }
}

extension TrackingType {
    var displayName: LocalizedStringResource {
        switch self {
        case .weightAndReps: "Weight × Reps"
        case .repsOnly: "Reps Only"
        case .assistedWeightAndReps: "Assisted"
        case .duration: "Duration"
        }
    }

    static let switchingHint: LocalizedStringResource =
        "With Reps Only, leave the weight blank for bodyweight, or enter kg to add weight."
}

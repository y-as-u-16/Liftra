enum MuscleGroup: String, Codable, CaseIterable, Sendable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case forearms
    case core
    case quadriceps
    case hamstrings
    case glutes
    case adductors
    case calves
    case fullBody
    case other
}

enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell
    case dumbbell
    case machine
    case cable
    case bodyweight
    case kettlebell
    case other
}

enum TrackingType: String, Codable, CaseIterable, Sendable {
    case weightAndReps
    case repsOnly
    case assistedWeightAndReps
    case duration
}

extension TrackingType {
    /// 利用者が切り替えられる記録方式（Issue #111）。アシストと時間は記録の形が違うので対象外。
    static let switchable: [TrackingType] = [.weightAndReps, .repsOnly]

    var isSwitchable: Bool {
        Self.switchable.contains(self)
    }

    var allowsBodyweight: Bool {
        self == .repsOnly
    }
}

/// セットに記録した重量が何を表すか。自己ベストと総重量の数え方がこれで変わる（Issue #135）。
enum WeightMeaning: Equatable, Sendable {
    case lifted
    case addedToBodyweight
    /// 補助の重さ。軽いほどきつい。
    case assistance
}

extension Exercise {
    var weightMeaning: WeightMeaning {
        if trackingType == .assistedWeightAndReps { return .assistance }
        return equipment == .bodyweight ? .addedToBodyweight : .lifted
    }
}

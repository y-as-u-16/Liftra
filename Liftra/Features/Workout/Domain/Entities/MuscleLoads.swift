import Foundation

struct MuscleLoad: Equatable, Sendable {
    let muscle: Muscle
    let setsPerWeek: Double
}

/// 分析の部位別の1行。筋肉が複数ある区分（胸・背中・肩・体幹）は、中の細かい部位に開ける。
struct MuscleGroupLoad: Identifiable, Equatable, Sendable {
    let group: MuscleGroup
    let setsPerWeek: Double
    let muscles: [MuscleLoad]
    var id: MuscleGroup { group }
}

/// 分析の部位別をホームの筋肉マップと同じ数え方で出す（Issue #79）。
/// 1セットは効く部位すべてに効き具合の重みを掛けて数えるため、部位の合計は総セット数より多くなる。
enum MuscleLoads {
    /// 画面は小数1桁で出すので、「0.0」と出てしまう行は出さない。
    static let minimumShown = 0.05

    static func make(workouts: [Workout], exercises: [Exercise], from start: Date, to end: Date, calendar: Calendar) -> [MuscleGroupLoad] {
        let known = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let groupSets = TrainingSummary.make(workouts: workouts) { known[$0]?.groupWeights }.setsByMuscleGroup
        let muscleSets = TrainingSummary.setsByMuscle(workouts: workouts) { known[$0]?.muscleWeights ?? [:] }
        let groupsPerWeek = MuscleVolume.setsPerWeek(sets: groupSets, from: start, to: end, calendar: calendar)
        let musclesPerWeek = MuscleVolume.setsPerWeek(sets: muscleSets, from: start, to: end, calendar: calendar)

        return groupsPerWeek
            .filter { $0.value >= minimumShown }
            .map { group, sets in
                MuscleGroupLoad(group: group, setsPerWeek: sets, muscles: muscles(of: group, in: musclesPerWeek))
            }
            .sorted(by: descending(\.setsPerWeek, then: \.group.sortIndex))
    }

    private static func muscles(of group: MuscleGroup, in setsPerWeek: [Muscle: Double]) -> [MuscleLoad] {
        guard group.muscles.count > 1 else { return [] }
        return group.muscles
            .compactMap { muscle in setsPerWeek[muscle].map { MuscleLoad(muscle: muscle, setsPerWeek: $0) } }
            .filter { $0.setsPerWeek >= minimumShown }
            .sorted(by: descending(\.setsPerWeek, then: \.muscle.sortIndex))
    }

    /// 同じ値なら図と一覧の並び順にして、開くたびに並びが入れ替わらないようにする。
    private static func descending<Item>(_ value: KeyPath<Item, Double>, then order: KeyPath<Item, Int>) -> (Item, Item) -> Bool {
        { lhs, rhs in
            lhs[keyPath: value] != rhs[keyPath: value]
                ? lhs[keyPath: value] > rhs[keyPath: value]
                : lhs[keyPath: order] < rhs[keyPath: order]
        }
    }
}

private extension MuscleGroup {
    var sortIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

private extension Muscle {
    var sortIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

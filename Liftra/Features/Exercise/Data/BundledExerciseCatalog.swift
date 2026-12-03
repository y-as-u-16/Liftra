import Foundation

struct BundledExerciseCatalog: BuiltInExerciseSource {
    enum CatalogError: Error {
        case resourceMissing
    }

    private let url: URL?

    init(bundle: Bundle = .main) {
        url = bundle.url(forResource: "exercises", withExtension: "json")
    }

    func load() throws -> [Exercise] {
        guard let url else { throw CatalogError.resourceMissing }
        let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
        return entries.map(\.exercise)
    }

    // 部位などの列挙値は厳密に読む。綴りの誤りがあれば読み込み自体を失敗させ、テストで気づけるようにする。
    private struct Entry: Decodable {
        let id: String
        let names: [String: String]
        let aliases: [String: [String]]
        let muscleGroup: MuscleGroup
        let primaryMuscle: Muscle
        let secondaryMuscles: [Muscle]?
        let equipment: Equipment
        let trackingType: TrackingType
        let defaultRestSeconds: Int?

        var exercise: Exercise {
            Exercise(
                id: UUID(),
                masterKey: id,
                names: names,
                aliases: aliases.keys.sorted().flatMap { aliases[$0] ?? [] },
                muscleGroup: muscleGroup,
                primaryMuscle: primaryMuscle,
                secondaryMuscles: secondaryMuscles ?? [],
                equipment: equipment,
                trackingType: trackingType,
                defaultRestSeconds: defaultRestSeconds,
                isCustom: false
            )
        }
    }
}

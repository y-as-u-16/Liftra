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

    private struct Entry: Decodable {
        let id: String
        let names: [String: String]
        let aliases: [String: [String]]

        var exercise: Exercise {
            Exercise(
                id: UUID(),
                masterKey: id,
                names: names,
                aliases: aliases.keys.sorted().flatMap { aliases[$0] ?? [] },
                isCustom: false
            )
        }
    }
}

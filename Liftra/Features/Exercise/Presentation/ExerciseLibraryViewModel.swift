import Foundation
import Observation

struct ExerciseSection: Identifiable, Equatable {
    let group: MuscleGroup
    let exercises: [Exercise]
    var id: MuscleGroup { group }
}

/// 種目の一覧と自作種目の作成（Issue #32）。トレーニング中でなくても種目を足せるようにする。
@MainActor
@Observable
final class ExerciseLibraryViewModel {
    private(set) var exercises: [Exercise] = []
    var searchText = ""
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies
    private let languageCode: String
    private let onExercisesChanged: @MainActor () -> Void

    init(
        dependencies: AppDependencies,
        languageCode: String = AppLanguage.currentCode,
        onExercisesChanged: @escaping @MainActor () -> Void = {}
    ) {
        self.dependencies = dependencies
        self.languageCode = languageCode
        self.onExercisesChanged = onExercisesChanged
    }

    func load() async {
        do {
            exercises = try await dependencies.getExercises.all()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func displayName(of exercise: Exercise) -> String {
        exercise.displayName(languageCode: languageCode)
    }

    /// 部位の順に並べ、部位の中は名前順。検索中は一致した種目だけ。
    var sections: [ExerciseSection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = query.isEmpty ? exercises : ExerciseMatcher.search(exercises, query: query)
        let byGroup = Dictionary(grouping: matched, by: \.muscleGroup)
        return MuscleGroup.allCases.compactMap { group in
            guard let members = byGroup[group], !members.isEmpty else { return nil }
            let sorted = members.sorted {
                displayName(of: $0).localizedStandardCompare(displayName(of: $1)) == .orderedAscending
            }
            return ExerciseSection(group: group, exercises: sorted)
        }
    }

    /// 失敗の理由を返す。作成シートの上で出すため、errorMessage には入れない。
    func create(name: String, muscleGroup: MuscleGroup) async -> LocalizedStringResource? {
        do {
            let created = try await dependencies.addCustomExercise.execute(name: name, muscleGroup: muscleGroup)
            // 作成は済んでいる。ここで失敗を返すと、押し直したときに同名エラーになる。
            exercises = (try? await dependencies.getExercises.all()) ?? exercises + [created]
            onExercisesChanged()
            return nil
        } catch {
            return ErrorMessages.message(for: error)
        }
    }
}

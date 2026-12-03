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
    /// 非表示にした標準種目。自作の種目は消したら戻さないので含めない。
    private(set) var hiddenBuiltIns: [Exercise] = []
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
            try await reload()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    /// 自作は「削除」、標準は「非表示」と呼び分けるが、どちらも記録を残すため一覧から外すだけ。
    func archive(_ exercise: Exercise) async {
        await change { try await dependencies.archiveExercise.archive(id: exercise.id) }
    }

    func restore(_ exercise: Exercise) async {
        await change { try await dependencies.archiveExercise.restore(id: exercise.id) }
    }

    func saveNote(_ text: String, for exercise: Exercise) async {
        await change {
            let saved = try await dependencies.setExerciseNote.execute(text, exerciseID: exercise.id)
            return saved != exercise.note
        }
    }

    private func change(_ operation: () async throws -> Bool) async {
        do {
            guard try await operation() else { return }
            try await reload()
            onExercisesChanged()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    private func reload() async throws {
        exercises = try await dependencies.getExercises.all()
        hiddenBuiltIns = try await dependencies.getExercises.archived().filter { !$0.isCustom }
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
    func create(name: String, muscle: Muscle?) async -> LocalizedStringResource? {
        do {
            let created = try await dependencies.addCustomExercise.execute(name: name, muscleGroup: muscle?.group ?? .other, primaryMuscle: muscle)
            // 作成は済んでいる。ここで失敗を返すと、押し直したときに同名エラーになる。
            exercises = (try? await dependencies.getExercises.all()) ?? exercises + [created]
            onExercisesChanged()
            return nil
        } catch {
            return ErrorMessages.message(for: error)
        }
    }
}

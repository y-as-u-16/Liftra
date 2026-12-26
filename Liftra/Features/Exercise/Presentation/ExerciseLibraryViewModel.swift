import Foundation
import Observation

struct ExerciseSection: Identifiable, Equatable {
    let group: MuscleGroup
    let exercises: [Exercise]
    var id: MuscleGroup { group }
}

enum ExerciseLibraryFilter: Hashable {
    case region(BodyRegion)
    case group(MuscleGroup)

    func includes(_ group: MuscleGroup) -> Bool {
        switch self {
        case .region(let region): group.bodyRegion == region
        case .group(let selected): group == selected
        }
    }

    func includes(_ section: ExerciseSection) -> Bool {
        includes(section.group)
    }

    var displayName: LocalizedStringResource {
        switch self {
        case .region(let region): region.displayName
        case .group(let group): group.displayName
        }
    }

    static func options(for sections: [ExerciseSection]) -> [ExerciseLibraryFilter] {
        options(forGroups: sections.map(\.group))
    }

    /// 上半身・下半身は、選んでも「すべて」と同じか空になるときは出さない。
    static func options(forGroups groups: [MuscleGroup]) -> [ExerciseLibraryFilter] {
        let regions = BodyRegion.allCases
            .map(ExerciseLibraryFilter.region)
            .filter { filter in
                groups.contains(where: filter.includes) && !groups.allSatisfy(filter.includes)
            }
        return regions + groups.map(ExerciseLibraryFilter.group)
    }
}

/// 種目が消えていたなどで変わらなかったときも、詳細画面の表示を元に戻せるよう、失敗と分けて返す。
enum TrackingTypeSaveOutcome: Equatable {
    case saved
    case unchanged
    case failed(LocalizedStringResource)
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
    var restoredNotice: RestoredExerciseNotice?
    @ObservationIgnored private var pendingNoteSave: Task<Void, Never>?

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

    /// 閉じてすぐ開き直しても古いメモが出ないよう、保存を待たずに一覧へ映し、保存は順番に流す。
    func saveNote(_ text: String, for exercise: Exercise) async {
        let previous = pendingNoteSave
        let current = Task { @MainActor [self] in
            await previous?.value
            do {
                let saved = try await dependencies.setExerciseNote.execute(text, exerciseID: exercise.id)
                guard saved != exercise.note else { return }
                onExercisesChanged()
            } catch {
                errorMessage = ErrorMessages.message(for: error)
            }
            // 先に映した値を保存の結果に合わせる。失敗したときは元のメモに戻る。
            try? await reload()
        }
        pendingNoteSave = current
        exercises = exercises.map { $0.id == exercise.id ? $0.with(note: Exercise.normalizedNote(text, replacing: $0.note)) : $0 }
        await current.value
    }

    /// 失敗の理由を返す。編集シートの上で出すため、errorMessage には入れない。
    func saveMuscles(_ targets: [MuscleTarget], for exercise: Exercise) async -> LocalizedStringResource? {
        do {
            guard try await dependencies.setExerciseMuscles.execute(targets, exerciseID: exercise.id) else { return nil }
        } catch {
            return ErrorMessages.message(for: error)
        }
        // 保存は済んでいる。読み直しに失敗しても、次に開いたときに読める。
        try? await reload()
        onExercisesChanged()
        return nil
    }

    /// 失敗の理由は詳細シートの上で出すため、errorMessage には入れない（Issue #111）。
    func saveTrackingType(_ trackingType: TrackingType, for exercise: Exercise) async -> TrackingTypeSaveOutcome {
        do {
            guard try await dependencies.setExerciseTrackingType.execute(trackingType, exerciseID: exercise.id) else {
                return .unchanged
            }
        } catch {
            return .failed(ErrorMessages.message(for: error))
        }
        // 保存は済んでいる。読み直しに失敗しても、次に開いたときに読める。
        try? await reload()
        onExercisesChanged()
        return .saved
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
    func create(
        name: String,
        equipment: Equipment = .other,
        trackingType: TrackingType = .weightAndReps,
        targets: [MuscleTarget]
    ) async -> LocalizedStringResource? {
        do {
            let added = try await dependencies.addCustomExercise.execute(
                name: name, muscleTargets: targets, equipment: equipment, trackingType: trackingType
            )
            let created = added.exercise
            // 作成は済んでいる。ここで失敗を返すと、押し直したときに同名エラーになる。
            // 非表示から戻した場合もあるので、非表示の一覧ごと読み直す。
            if (try? await reload()) == nil, !exercises.contains(where: { $0.id == created.id }) {
                exercises = exercises + [created]
            }
            restoredNotice = RestoredExerciseNotice(added, name: displayName(of: created))
            onExercisesChanged()
            return nil
        } catch {
            return ErrorMessages.message(for: error)
        }
    }
}

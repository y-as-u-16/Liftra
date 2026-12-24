import Foundation
import Observation
import SwiftUI
import UIKit

/// 回す順番の1枠。同じメニューが何度も出るので、行の区別に枠ごとの ID を持つ。
struct RotationSlot: Identifiable, Equatable {
    let id: UUID
    let routine: Routine
}

@MainActor
@Observable
final class SplitViewModel {
    private(set) var split: Split = .empty
    private(set) var slots: [RotationSlot] = []
    private(set) var catalog: [Exercise] = []
    private var archived: [Exercise] = []
    private(set) var isSavingRotation = false
    var errorMessage: LocalizedStringResource?
    var toast: Toast?

    var routines: [Routine] { split.routines }

    private let dependencies: AppDependencies
    let languageCode: String
    private let onExercisesChanged: @MainActor () -> Void
    private let copyToPasteboard: @MainActor (String) -> Void
    let library: ExerciseLibraryViewModel

    init(
        dependencies: AppDependencies,
        languageCode: String = AppLanguage.currentCode,
        onExercisesChanged: @escaping @MainActor () -> Void = {},
        copyToPasteboard: @escaping @MainActor (String) -> Void = { UIPasteboard.general.string = $0 }
    ) {
        self.dependencies = dependencies
        self.languageCode = languageCode
        self.onExercisesChanged = onExercisesChanged
        self.copyToPasteboard = copyToPasteboard
        library = ExerciseLibraryViewModel(
            dependencies: dependencies,
            languageCode: languageCode,
            onExercisesChanged: onExercisesChanged
        )
    }

    func load() async {
        await perform {
            show(try await dependencies.getSplit.execute())
            catalog = try await dependencies.getExercises.all()
            archived = try await dependencies.getExercises.archived()
        }
    }

    func apply(_ template: SplitTemplate) async {
        await perform {
            if catalog.isEmpty { catalog = try await dependencies.getExercises.all() }
            _ = try await dependencies.applySplitTemplate.execute(template.routines(using: catalog))
            show(try await dependencies.getSplit.execute())
        }
    }

    func duplicate(_ routine: Routine) async {
        await perform {
            _ = try await dependencies.duplicateRoutine.execute(routine, copyLabel: String(localized: "Copy"))
            show(try await dependencies.getSplit.execute())
        }
    }

    func copySplit() async {
        copyToPasteboard(await textFormatter().text(for: split))
        toast = Toast(message: "Split copied")
    }

    func copyMenu(_ routine: Routine) async {
        copyToPasteboard(await textFormatter().text(for: routine))
        toast = Toast(message: "Menu copied")
    }

    /// 休憩タイマーの設定は別の画面で変わるので、コピーするたびに読む。
    private func textFormatter() async -> RoutineTextFormatter {
        await .make(exercises: catalog + archived, languageCode: languageCode, dependencies: dependencies)
    }

    func delete(at offsets: IndexSet) async {
        let ids = offsets.map { routines[$0].id }
        await perform {
            for id in ids {
                try await dependencies.deleteRoutine.execute(id: id)
            }
            show(try await dependencies.getSplit.execute())
        }
    }

    func move(from source: IndexSet, to destination: Int) async {
        var reordered = routines
        reordered.move(fromOffsets: source, toOffset: destination)
        await perform {
            try await dependencies.reorderRoutines.execute(ids: reordered.map(\.id))
            show(try await dependencies.getSplit.execute())
        }
    }

    func setRotationEnabled(_ isEnabled: Bool) async {
        await dependencies.setRotationEnabled.execute(isEnabled)
        await perform { show(try await dependencies.getSplit.execute()) }
    }

    func addToRotation(_ routine: Routine) async {
        await saveRotation(slots + [RotationSlot(id: UUID(), routine: routine)])
    }

    func removeFromRotation(at offsets: IndexSet) async {
        var remaining = slots
        remaining.remove(atOffsets: offsets)
        // 空にすると「メニューの並び順」に戻ってしまい、消したはずの日が全部戻って見える。
        guard !remaining.isEmpty else { return }
        await saveRotation(remaining)
    }

    func moveRotation(from source: IndexSet, to destination: Int) async {
        var reordered = slots
        reordered.move(fromOffsets: source, toOffset: destination)
        await saveRotation(reordered)
    }

    /// 保存中の並びはまだ保存先と一致しないので、選んでも次に読んだときに使われない。保存が終わるまで受けない。
    func chooseNext(at index: Int) async {
        guard !isSavingRotation, split.isRotationEnabled else { return }
        await dependencies.chooseNextInRotation.execute(index: index, in: split.rotation.map(\.id))
        await perform { show(try await dependencies.getSplit.execute()) }
    }

    /// 手を離した直後に並びを反映し、保存が終わるまで次の操作は受けない。
    /// 保存前の並びを元に次の操作を組むと、先の変更が消えるため。
    private func saveRotation(_ newSlots: [RotationSlot]) async {
        guard !isSavingRotation else { return }
        isSavingRotation = true
        defer { isSavingRotation = false }
        slots = newSlots
        // 「次」は記録と照らし直すまで分からないので、保存中は出さない。
        split = Split(routines: split.routines, rotation: newSlots.map(\.routine), isRotationEnabled: split.isRotationEnabled, nextIndex: nil, lastPerformedDates: split.lastPerformedDates, coversAllHistory: split.coversAllHistory)
        do {
            try await dependencies.saveRotation.execute(newSlots.map(\.routine.id))
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
        // 失敗したときも、画面を保存先の並びに戻す。
        await perform { show(try await dependencies.getSplit.execute()) }
    }

    /// 位置とメニューが変わらない枠は ID を引き継ぎ、行が作り直されて見えないようにする。
    private func show(_ newSplit: Split) {
        let previous = slots
        slots = newSplit.rotation.enumerated().map { index, routine in
            if previous.indices.contains(index), previous[index].routine.id == routine.id {
                return RotationSlot(id: previous[index].id, routine: routine)
            }
            return RotationSlot(id: UUID(), routine: routine)
        }
        split = newSplit
    }

    func makeEditor(for routine: Routine?) -> RoutineEditorViewModel {
        RoutineEditorViewModel(
            routine: routine ?? Routine(id: UUID(), name: "", targetMuscles: [], exercises: [], sortOrder: routines.count),
            catalog: catalog,
            archived: archived,
            dependencies: dependencies,
            languageCode: languageCode,
            onExercisesChanged: onExercisesChanged,
            copyToPasteboard: copyToPasteboard
        )
    }

    private func perform(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

@MainActor
@Observable
final class RoutineEditorViewModel: Identifiable {
    let id = UUID()
    var draft: Routine
    /// 種目一覧と同じく、検索し直したらチップは「すべて」に戻す。
    var searchText = "" {
        didSet { if searchText != oldValue { exerciseFilter = nil } }
    }
    /// 切り替えで選んだチップが消えたら外す。戻したときに前の絞り込みが勝手に復活しないようにする。
    var showsAllExercises = false {
        didSet { exerciseFilter = pickerContent.activeFilter }
    }
    var exerciseFilter: ExerciseLibraryFilter?
    private(set) var isSaved = false
    var errorMessage: LocalizedStringResource?
    var restoredNotice: RestoredExerciseNotice?
    var toast: Toast?

    private(set) var catalog: [Exercise]
    /// 選ぶ候補には出さないが、メニューに入ったまま非表示にした種目の名前と部位を引くために持つ。
    private let archived: [Exercise]
    private let dependencies: AppDependencies
    private let languageCode: String
    private let onExercisesChanged: @MainActor () -> Void
    private let copyToPasteboard: @MainActor (String) -> Void

    init(
        routine: Routine,
        catalog: [Exercise],
        archived: [Exercise] = [],
        dependencies: AppDependencies,
        languageCode: String,
        onExercisesChanged: @escaping @MainActor () -> Void = {},
        copyToPasteboard: @escaping @MainActor (String) -> Void = { UIPasteboard.general.string = $0 }
    ) {
        draft = routine
        self.catalog = catalog
        self.archived = archived
        self.dependencies = dependencies
        self.languageCode = languageCode
        self.onExercisesChanged = onExercisesChanged
        self.copyToPasteboard = copyToPasteboard
    }

    /// 保存前でも、画面に見えている内容をコピーする。
    func copyMenu() async {
        let formatter = await RoutineTextFormatter.make(exercises: catalog + archived, languageCode: languageCode, dependencies: dependencies)
        copyToPasteboard(formatter.text(for: draft))
        toast = Toast(message: "Menu copied")
    }

    /// 検索した名前の種目が無いときだけ、その名前で作れるようにする。
    var canCreateFromSearch: Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !query.isEmpty && ExerciseMatcher.exactMatch(in: catalog, name: query) == nil
    }

    /// 対象部位が1つなら、その部位の種目として作る。複数だとどれか決められないので「その他」。
    /// 失敗の理由を返す。種目選びのシートの上で出すため、errorMessage には入れない。
    func createFromSearchAndAdd() async -> LocalizedStringResource? {
        let muscle = draft.targetMuscles.count == 1 ? draft.targetMuscles[0] : .other
        do {
            let added = try await dependencies.addCustomExercise.execute(name: searchText, muscleGroup: muscle)
            let created = added.exercise
            restoredNotice = RestoredExerciseNotice(added, name: displayName(of: created))
            // 作成は済んでいる。ここで失敗を返すと、押し直したときに同名エラーになる。
            catalog = (try? await dependencies.getExercises.all()) ?? catalog + [created]
            onExercisesChanged()
            add(created)
            return nil
        } catch {
            return ErrorMessages.message(for: error)
        }
    }

    func displayName(of exercise: Exercise) -> String {
        exercise.displayName(languageCode: languageCode)
    }

    func exercise(for planned: RoutineExercise) -> Exercise? {
        (catalog + archived).first { $0.id == planned.exerciseID }
    }

    func toggle(_ muscle: MuscleGroup) {
        if draft.targetMuscles.contains(muscle) {
            draft.targetMuscles.removeAll { $0 == muscle }
        } else {
            draft.targetMuscles.append(muscle)
        }
    }

    /// 選択肢・有効なチップ・種目を別々に計算すると検索を何度も回すため、まとめて返し body で1回だけ読む。
    var pickerContent: ExercisePickerContent {
        let pool = scopedCandidates
        let present = Set(pool.map(\.muscleGroup))
        let groups = MuscleGroup.allCases.filter(present.contains)
        // 部位が1つしか無ければ絞る意味が無い。
        let options = groups.count > 1 ? ExerciseLibraryFilter.options(forGroups: groups) : []
        // スイッチや対象部位の変更で選んだチップが無くなったら「すべて」として扱う。
        let active = exerciseFilter.flatMap { options.contains($0) ? $0 : nil }
        let exercises = active.map { filter in pool.filter { filter.includes($0.muscleGroup) } } ?? pool
        return ExercisePickerContent(options: options, activeFilter: active, exercises: exercises)
    }

    /// 検索中は、対象部位に入れていない種目も探せるよう全種目から選ぶ。
    private var scopedCandidates: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pool = query.isEmpty ? catalog : ExerciseMatcher.search(catalog, query: query)
        guard !showsAllExercises, !draft.targetMuscles.isEmpty, query.isEmpty else { return pool }
        return pool.filter { exercise in
            !exercise.trainedGroups.isDisjoint(with: draft.targetMuscles)
        }
    }

    func add(_ exercise: Exercise) {
        guard !draft.exercises.contains(where: { $0.exerciseID == exercise.id }) else { return }
        draft.exercises.append(
            RoutineExercise(
                id: UUID(),
                exerciseID: exercise.id,
                setCount: 3,
                targetWeightKg: nil,
                targetReps: nil,
                restSeconds: nil,
                sortOrder: draft.exercises.count
            )
        )
        selectTarget(exercise.mainGroup)
        searchText = ""
    }

    /// 補助の部位まで入れると関係の薄い部位まで点くので、主な部位だけ入れる（Issue #114）。
    /// 外すのは自動ではしない。手で選んだ部位と区別できないため。
    private func selectTarget(_ muscle: MuscleGroup) {
        guard muscle != .other, !draft.targetMuscles.contains(muscle) else { return }
        draft.targetMuscles.append(muscle)
    }

    func removeExercises(at offsets: IndexSet) {
        draft.exercises.remove(atOffsets: offsets)
    }

    func moveExercises(from source: IndexSet, to destination: Int) {
        draft.exercises.move(fromOffsets: source, toOffset: destination)
    }

    func save() async {
        do {
            draft = try await dependencies.saveRoutine.execute(draft)
            isSaved = true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

struct ExercisePickerContent {
    let options: [ExerciseLibraryFilter]
    let activeFilter: ExerciseLibraryFilter?
    let exercises: [Exercise]
}

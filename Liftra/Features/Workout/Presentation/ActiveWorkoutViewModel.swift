import Foundation
import Observation

@MainActor
@Observable
final class ActiveWorkoutViewModel: Identifiable {
    let id = UUID()
    private(set) var workout: Workout?
    private(set) var catalog: [Exercise] = []
    private(set) var previousRecords: [UUID: PreviousRecord] = [:]
    private(set) var isBusy = false
    private(set) var isFinished = false
    var weightText = ""
    var repsText = ""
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

    var activeExercise: WorkoutExercise? {
        workout?.activeExercise
    }

    var searchResults: [Exercise] {
        let query = trimmedSearchText
        guard !query.isEmpty else {
            return catalog.sorted { ($0.muscleGroup.sortKey, displayName(of: $0)) < ($1.muscleGroup.sortKey, displayName(of: $1)) }
        }
        return ExerciseMatcher.search(catalog, query: query)
    }

    /// 検索語と同名の種目が無いときだけ「作成」を出す。同名を作ると Siri が聞き返す原因になる。
    var canCreateFromSearch: Bool {
        let query = trimmedSearchText
        return !query.isEmpty && ExerciseMatcher.exactMatch(in: catalog, name: query) == nil
    }

    func displayName(of exercise: Exercise) -> String {
        exercise.displayName(languageCode: languageCode)
    }

    func catalogEntry(for workoutExercise: WorkoutExercise) -> Exercise? {
        catalog.first { $0.id == workoutExercise.exerciseID }
    }

    /// Siri など画面の外で記録が変わることがあるため、前面に戻るたびに呼ばれる。
    /// 読み直しは何度呼んでも安全なので、記録中の再入防止（isBusy）とは分けて扱う。
    func load() async {
        let previousActiveID = activeExercise?.id
        do {
            workout = try await dependencies.getActiveWorkout.execute()
            catalog = try await dependencies.getExercises.all()
            for exercise in workout?.exercises ?? [] {
                try await loadPreviousRecord(for: exercise.exerciseID)
            }
            prefill(onlyIfExerciseChangedFrom: previousActiveID)
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    func select(_ workoutExercise: WorkoutExercise) async {
        await addExercise(id: workoutExercise.exerciseID)
    }

    func addExercise(_ exercise: Exercise) async {
        await addExercise(id: exercise.id)
        searchText = ""
    }

    func createAndAddExercise() async {
        var created: Exercise?
        await perform {
            created = try await dependencies.addCustomExercise.execute(name: searchText)
            catalog = try await dependencies.getExercises.all()
            onExercisesChanged()
        }
        if let created {
            await addExercise(created)
        }
    }

    func completeSet() async {
        guard let active = activeExercise else {
            errorMessage = "Add an exercise to start logging."
            return
        }
        guard let weight = Double(weightText.replacingOccurrences(of: ",", with: ".")), let reps = Int(repsText) else {
            errorMessage = "Enter the weight and reps as numbers."
            return
        }
        await perform {
            _ = try await dependencies.logSet.execute(
                exerciseID: active.exerciseID,
                input: SetInput(weightKg: weight, reps: reps, source: .manual)
            )
            workout = try await dependencies.getActiveWorkout.execute()
            prefill()
        }
    }

    func undoLastSet() async {
        await perform {
            _ = try await dependencies.undoLastSet.execute()
            workout = try await dependencies.getActiveWorkout.execute()
            prefill()
        }
    }

    func finish() async {
        await perform {
            workout = try await dependencies.finishWorkout.execute()
            isFinished = true
        }
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func addExercise(id: UUID) async {
        let previousActiveID = activeExercise?.id
        await perform {
            workout = try await dependencies.addExerciseToWorkout.execute(exerciseID: id)
            try await loadPreviousRecord(for: id)
            prefill(onlyIfExerciseChangedFrom: previousActiveID)
        }
    }

    private func loadPreviousRecord(for exerciseID: UUID) async throws {
        guard previousRecords[exerciseID] == nil else { return }
        previousRecords[exerciseID] = try await dependencies.getPreviousRecord.execute(exerciseID: exerciseID)
    }

    private func prefill(onlyIfExerciseChangedFrom previousActiveID: UUID?) {
        // 同じ種目のままなら、利用者が入力途中の値を上書きしない。
        guard activeExercise?.id != previousActiveID else { return }
        prefill()
    }

    /// 設計書 8.2「前回の重量・回数を自動入力」。今回すでに組んだセットがあれば直前に挙げた値を、
    /// まだなら前回の1セット目を入れる。どちらも無ければ空にする（前の種目の値で誤って記録しないため）。
    private func prefill() {
        guard let active = activeExercise else { return }
        let suggestion = active.completedSets.last
            ?? previousRecords[active.exerciseID]?.suggestedSet(at: 0)
        guard let suggestion, let weight = suggestion.weightKg, let reps = suggestion.reps else {
            weightText = ""
            repsText = ""
            return
        }
        weightText = SetMessages.weightText(weight)
        repsText = String(reps)
    }

    // 処理中の再入を断る。ボタンの連打で同じセットが二重に記録されるのを防ぐ。
    private func perform(_ operation: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await operation()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

private extension MuscleGroup {
    var sortKey: Int {
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }
}

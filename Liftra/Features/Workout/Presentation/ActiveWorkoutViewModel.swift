import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ActiveWorkoutViewModel: Identifiable {
    let id = UUID()
    private(set) var workout: Workout?
    private(set) var catalog: [Exercise] = []
    /// 途中で非表示にした種目も、記録中の行に名前と部位を出すために持つ。
    private var archived: [Exercise] = []
    private(set) var previousRecords: [UUID: PreviousRecord] = [:]
    private(set) var targetMuscles: [MuscleGroup] = []
    private var routineTargetReps: [UUID: Int] = [:]
    private var appliedSuggestion: AppliedSuggestion?
    private(set) var isBusy = false
    private var isFinishing = false
    private(set) var isFinished = false
    /// 保存して終えた直後のまとめ。閉じるまで記録画面に出す（Issue #80）。
    private(set) var summary: WorkoutSummary?
    /// まとめで「ルーティンに入れる」を出す種目（Issue #146）。
    private(set) var routineAdditions: RoutineAdditions?
    /// 終える直前の内容。まとめから続きに戻るときに、やらずに残した種目も元に戻す（Issue #145）。
    private var workoutBeforeFinish: Workout?
    /// 入れ替える種目。nil なら追加シートは種目を足す。
    var replacingExerciseID: UUID?
    /// 足した直後の種目。追加シートが閉じたら画面に見せて知らせる（Issue #123）。
    private(set) var addition: ExerciseAddition?
    /// 今の種目の間に足した種目。続けて足したときに足した順に並べる。
    private var recentAdditions: RecentAdditions?
    /// 休憩タイマーを使わない人には、種目ごとの休憩時間も出さない（Issue #56）。
    private(set) var isRestTimerEnabled = RestTimerSetting.isEnabledByDefault
    /// 書いている途中のメモ（種目 ID → 文字）。行が画面の外に出たり読み直したりしても消えないよう、画面ではなくここで持つ。
    private(set) var noteDrafts: [UUID: String] = [:]
    /// 表の行に「保存値に合わせ直して」と伝えるための番号。保存に失敗したときに増やす。
    private(set) var revision = 0
    @ObservationIgnored private var pendingStep: Task<Void, Never>?
    var searchText = ""
    var showsAllExercises = false
    var errorMessage: LocalizedStringResource?
    var restoredNotice: RestoredExerciseNotice?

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

    // MARK: 表示用

    var exercises: [WorkoutExercise] {
        workout?.orderedExercises ?? []
    }

    /// 種目の追加候補。ルーティンから始めたときは、その日の対象部位で絞る（Issue #10）。
    var searchResults: [Exercise] {
        let query = trimmedSearchText
        if !query.isEmpty {
            return ExerciseMatcher.search(catalog, query: query)
        }
        let sorted = catalog.sorted { ($0.muscleGroup.sortKey, displayName(of: $0)) < ($1.muscleGroup.sortKey, displayName(of: $1)) }
        guard !showsAllExercises, !targetMuscles.isEmpty else { return sorted }
        return sorted.filter { exercise in
            !exercise.trainedGroups.isDisjoint(with: targetMuscles)
        }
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
        (catalog + archived).first { $0.id == workoutExercise.exerciseID }
    }

    /// 表の「前回」列。ウォームアップはウォームアップ同士、本番は本番同士で同じ順番のセット。
    func previousSet(for workoutExercise: WorkoutExercise, at index: Int) -> WorkoutSet? {
        guard let record = previousRecords[workoutExercise.exerciseID], index < workoutExercise.sets.count else { return nil }
        let set = workoutExercise.sets[index]
        let isWarmup = set.setType == .warmup
        let ordinal = workoutExercise.sets.prefix(index).filter { ($0.setType == .warmup) == isWarmup }.count
        return record.matchingSet(type: set.setType, ordinal: ordinal)
    }

    /// 自重に足した重りや補助の重さからは、挙げた重さの目安を出せない。ウォームアップは詳細と同じく比べない。
    func showsEstimate(of set: WorkoutSet, in workoutExercise: WorkoutExercise) -> Bool {
        guard set.setType != .warmup, let exercise = catalogEntry(for: workoutExercise) else { return false }
        return exercise.trackingType == .weightAndReps && exercise.weightMeaning == .lifted
    }

    /// 下部バーの「前回」。次のセットと同じ種類・同じ順番の、前回のセット。
    var previousOfNextSet: WorkoutSet? {
        guard let id = workout?.nextSet?.set.id,
              let exercise = exercises.first(where: { $0.sets.contains { $0.id == id } }),
              let index = exercise.sets.firstIndex(where: { $0.id == id }) else { return nil }
        return previousSet(for: exercise, at: index)
    }

    /// 種目を選ぶ一覧の「前回」。選ぶとすぐに記録するセットの値を見せる。
    func previousOfFirstPlannedSet(for exercise: WorkoutExercise) -> WorkoutSet? {
        exercise.sets.firstIndex { $0.completedAt == nil }.flatMap { previousSet(for: exercise, at: $0) }
    }

    /// 下部バーに出すもの。休憩が終わったかは時刻で決まるため、表示する時刻を受け取る。
    func barState(at now: Date) -> WorkoutBarState {
        guard let workout else { return .empty }
        if let rest = workout.rest, rest.isRunning(at: now) { return .rest(rest) }
        if let next = workout.nextSet { return .next(next) }
        // セットを全部消した種目が残っていると「すべて終わった」は誤りになるため、そちらを先に案内する。
        if let empty = exercises.first(where: { $0.sets.isEmpty }) { return .noSets(empty) }
        return workout.completedSetCount > 0 ? .allDone : .empty
    }

    // MARK: 読み込み

    /// Siri など画面の外で記録が変わることがあるため、前面に戻るたびに呼ばれる。
    /// 読み直しは何度呼んでも安全なので、記録中の再入防止（isBusy）とは分けて扱う。
    func load() async {
        guard summary == nil, !isFinishing else { return }
        isRestTimerEnabled = await dependencies.getRestTimerEnabled.execute()
        do {
            workout = try await dependencies.getActiveWorkout.execute()
            catalog = try await dependencies.getExercises.all()
            archived = try await dependencies.getExercises.archived()
            if let routineID = workout?.routineID,
               let routine = try await dependencies.getRoutines.execute().first(where: { $0.id == routineID }) {
                targetMuscles = routine.targetMuscles
                routineTargetReps = Dictionary(
                    routine.exercises.compactMap { planned in planned.targetReps.map { (planned.exerciseID, $0) } },
                    uniquingKeysWith: { first, _ in first }
                )
            }
            for exercise in workout?.exercises ?? [] {
                try await loadPreviousRecord(for: exercise.exerciseID)
            }
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    // MARK: 表の操作

    /// 回数のみの種目は重量欄を空けると自重として記録する（Issue #111）。読めない文字は種目によらず断る。
    func complete(_ set: WorkoutSet, weightText: String, repsText: String) async {
        let weightInput = weightText.trimmingCharacters(in: .whitespaces)
        let parsed = Self.parseWeight(weightInput)
        let isBodyweight = weightInput.isEmpty && allowsBodyweight(forSetID: set.id)
        guard parsed != nil || isBodyweight, let reps = Self.parseReps(repsText) else {
            errorMessage = "Enter the weight and reps as numbers."
            return
        }
        let weight = bodyweightAdjusted(parsed, forSetID: set.id)
        await edit(.completeSet(setID: set.id, weightKg: weight, reps: reps, source: .manual))
    }

    // 回数のみの種目の 0 kg は自重として残す。「0 kg × 10」と出さないため（#111）。
    private func bodyweightAdjusted(_ weight: Double?, forSetID setID: UUID) -> Double? {
        weight == 0 && allowsBodyweight(forSetID: setID) ? nil : weight
    }

    /// 重量を空けて自重として記録できる種目か。カタログに無い種目は今までどおり重量を求める。
    func allowsBodyweight(_ workoutExercise: WorkoutExercise) -> Bool {
        catalogEntry(for: workoutExercise)?.trackingType.allowsBodyweight == true
    }

    private func allowsBodyweight(forSetID setID: UUID) -> Bool {
        let owner = exercises.first { $0.sets.contains { $0.id == setID } }
        return owner.map { allowsBodyweight($0) } ?? false
    }

    var nextSetAllowsBodyweight: Bool {
        guard let id = workout?.nextSet?.set.id else { return false }
        return allowsBodyweight(forSetID: id)
    }

    /// 種目の記録方式を切り替える（Issue #111）。種目タブにも同じ値が出るよう、変えたら知らせる。
    func setTrackingType(_ trackingType: TrackingType, for workoutExercise: WorkoutExercise) async {
        // 直前の保存が終わる前に選ぶと perform が黙って捨てるため、終わるまで待つ。
        await waitUntilIdle()
        var changed = false
        await perform {
            changed = try await dependencies.setExerciseTrackingType.execute(
                trackingType, exerciseID: workoutExercise.exerciseID
            )
        }
        guard changed else { return }
        // 保存は済んでいる。読み直しに失敗しても次に開いたときに読めるので、エラーにしない。
        if let visible = try? await dependencies.getExercises.all() { catalog = visible }
        if let hidden = try? await dependencies.getExercises.archived() { archived = hidden }
        onExercisesChanged()
    }

    /// 表で直した値を保存する。空欄は「未入力」として保存する（完了済みのセットは回数を空にできない）。
    /// 入力欄を離れた後は打ち直しの機会が無いため、ほかの保存と重なっても捨てずに順番を待つ。
    func updateValues(_ set: WorkoutSet, weightText: String, repsText: String) async {
        await enqueueStep { [self] in
            // 待つ間に記録済みになっていることがあるため、今の状態で見直す。
            guard let current = exercises.lazy.flatMap(\.sets).first(where: { $0.id == set.id }) else { return }
            await storeValues(current, weightText: weightText, repsText: repsText)
        }
    }

    private func storeValues(_ set: WorkoutSet, weightText: String, repsText: String) async {
        let weightInput = weightText.trimmingCharacters(in: .whitespaces)
        let repsInput = repsText.trimmingCharacters(in: .whitespaces)
        let parsed = weightInput.isEmpty ? nil : Self.parseWeight(weightInput)
        let reps = repsInput.isEmpty ? nil : Int(repsInput)
        guard weightInput.isEmpty || parsed != nil, repsInput.isEmpty || reps != nil else {
            errorMessage = "Enter the weight and reps as numbers."
            revision += 1
            return
        }
        let weight = bodyweightAdjusted(parsed, forSetID: set.id)
        // 自重を許さない種目では、記録済みのセットの重量を新たに空にさせない。
        // 回数のみで自重として記録した後に切り替えたセットは、空のまま回数を直せるようにする。
        if set.completedAt != nil, weight == nil, set.weightKg != nil, !allowsBodyweight(forSetID: set.id) {
            errorMessage = ErrorMessages.message(for: WorkoutError.invalidWeight)
            revision += 1
            return
        }
        let becomesBodyweight = weight == nil && set.weightKg != nil && allowsBodyweight(forSetID: set.id)
        await edit(becomesBodyweight
            ? .useBodyweight(setID: set.id, reps: reps)
            : .updateSet(setID: set.id, weightKg: weight, reps: reps))
        // 保存できなかった値が表に残ると、記録されたと誤解されるため保存値に戻す。
        // 打った 0 を自重にしたときも、保存値が空のままだと表が「0」を出し続けるため合わせ直す。
        if errorMessage != nil || weight != parsed {
            revision += 1
        }
    }

    func uncomplete(_ set: WorkoutSet) async {
        await edit(.uncompleteSet(setID: set.id))
    }

    func addSet(to exercise: WorkoutExercise) async {
        await edit(.addSet(workoutExerciseID: exercise.id))
    }

    func setType(_ type: SetType, of set: WorkoutSet) async {
        await edit(.setType(setID: set.id, type: type))
    }

    func remove(_ set: WorkoutSet) async {
        await edit(.removeSet(setID: set.id))
    }

    func remove(_ exercise: WorkoutExercise) async {
        await edit(.removeExercise(workoutExerciseID: exercise.id))
    }

    func move(_ exercise: WorkoutExercise, by offset: Int) async {
        await edit(.moveExercise(workoutExerciseID: exercise.id, offset: offset))
    }

    /// 今の種目にする。並び順は変えない。変えられたら true。
    @discardableResult
    func select(_ exercise: WorkoutExercise) async -> Bool {
        // 直前の保存が終わる前に選ぶと perform が黙って捨てるため、終わるまで待つ。
        await waitUntilIdle()
        return await perform {
            // セットが無いままだと、選んでも下部バーが別の種目を指す。
            if exercises.first(where: { $0.id == exercise.id })?.sets.isEmpty == true {
                workout = try await dependencies.editWorkout.execute(.addSet(workoutExerciseID: exercise.id))
            }
            workout = try await dependencies.editWorkout.execute(.selectExercise(workoutExerciseID: exercise.id))
        }
    }

    func canMoveToNext(_ exercise: WorkoutExercise) -> Bool {
        workout?.canMoveToNext(exercise.id) == true
    }

    func canMoveToLast(_ exercise: WorkoutExercise) -> Bool {
        workout?.canMoveToLast(exercise.id) == true
    }

    /// 並べ替えられたときだけ true を返す。
    func moveToNext(_ exercise: WorkoutExercise) async -> Bool {
        await edit(.moveExerciseToNext(workoutExerciseID: exercise.id))
    }

    func moveToLast(_ exercise: WorkoutExercise) async -> Bool {
        await edit(.moveExerciseToLast(workoutExerciseID: exercise.id))
    }

    func setRest(_ seconds: Int, for exercise: WorkoutExercise) async {
        await perform {
            workout = try await dependencies.setRestDuration.execute(workoutExerciseID: exercise.id, seconds: seconds)
        }
    }

    // MARK: 今日のメモ（#134）

    /// 直前にその種目をした回のメモ。それより古い回へはさかのぼらない（もう直したことを言われ続けるため）。
    func previousNote(for exercise: WorkoutExercise) -> String? {
        previousRecords[exercise.exerciseID]?.note
    }

    /// 書きかけも含めて、消えると困るメモがあるか。
    func hasNote(_ exercise: WorkoutExercise) -> Bool {
        guard let draft = noteDrafts[exercise.id] else { return exercise.note != nil }
        return Exercise.normalizedNote(draft) != nil
    }

    func beginNote(for exercise: WorkoutExercise) {
        guard noteDrafts[exercise.id] == nil else { return }
        noteDrafts[exercise.id] = exercise.note ?? ""
    }

    func changeNote(_ text: String, for id: UUID) {
        guard noteDrafts[id] != nil else { return }
        noteDrafts[id] = text
    }

    /// 保存できたら true。できなかったときは、打ち直させないよう書いた文字を残す。
    @discardableResult
    func saveNote(for id: UUID, endsEditing: Bool = true) async -> Bool {
        // 直前の保存が終わる前だと perform が黙って捨てるため、終わるまで待つ。
        await waitUntilIdle()
        guard let draft = noteDrafts[id] else { return true }
        guard let exercise = exercises.first(where: { $0.id == id }) else {
            noteDrafts[id] = nil
            return true
        }
        if Exercise.normalizedNote(draft, replacing: exercise.note) != exercise.note {
            guard await edit(.setExerciseNote(workoutExerciseID: id, text: draft)) else { return false }
        }
        if endsEditing, noteDrafts[id] == draft { noteDrafts[id] = nil }
        return true
    }

    @discardableResult
    func saveNoteDrafts(endsEditing: Bool = true) async -> Bool {
        var savesAll = true
        for id in noteDrafts.keys {
            savesAll = await saveNote(for: id, endsEditing: endsEditing) && savesAll
        }
        return savesAll
    }

    func deleteNote(for id: UUID) async {
        await waitUntilIdle()
        guard await edit(.setExerciseNote(workoutExerciseID: id, text: "")) else { return }
        noteDrafts[id] = nil
    }

    /// Siri の記録中は許可を求められないため、記録画面を開いたこの時点で求める。
    /// 通知は休憩の終わりを知らせるためだけに使うので、休憩タイマーを使う人にだけ許可を求める。
    func requestNotificationPermission() async {
        guard isRestTimerEnabled else { return }
        await dependencies.requestNotificationPermission()
    }

    /// Siri やロック画面で変わったトレーニングだけを読み直す（種目マスタや前回記録は読み直さない）。
    func reloadWorkout() async {
        guard summary == nil, !isFinishing else { return }
        do {
            workout = try await dependencies.getActiveWorkout.execute()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }

    // MARK: 下部バー

    static let weightStepKg = 2.5

    /// 下部バーの「残りを ○ kg に」。前回の達成状況から上げられ、今日まだ本番セットを始めていないときだけ出す（Issue #45）。
    /// アシスト種目は重いほど楽になるため、重量×回数の種目に限る。
    var suggestedWeightForNextSet: Double? {
        guard let next = workout?.nextSet?.set, next.setType.carriesWeightForward,
              let exercise = exercises.first(where: { $0.sets.contains { $0.id == next.id } }),
              catalogEntry(for: exercise)?.trackingType == .weightAndReps,
              !exercise.sets.contains(where: { $0.completedAt != nil && $0.setType.carriesWeightForward }),
              let suggestion = previousRecords[exercise.exerciseID]?.suggestedNextWeight(
                  targetReps: routineTargetReps[exercise.exerciseID],
                  stepKg: Self.weightStepKg
              ),
              (next.weightKg ?? 0) < suggestion else { return nil }
        return suggestion
    }

    /// 提案を入れた直後だけ「元に戻す」を出す。次のセットを記録したり重さを変えたりしたら消える。
    var canUndoSuggestedWeight: Bool {
        guard let applied = appliedSuggestion, let next = workout?.nextSet?.set else { return false }
        return next.id == applied.setID && next.weightKg == applied.weightKg
    }

    /// 次のセットの重さだけを変える。同じ予定の後ろのセットには Workout 側の引き継ぎで1回の保存で入り、
    /// 重さの違うセット（ピラミッドなど）は変わらない。
    func applySuggestedWeight() async {
        await enqueueStep { [self] in
            guard let suggestion = suggestedWeightForNextSet, let next = workout?.nextSet?.set else { return }
            await edit(.updateSet(setID: next.id, weightKg: suggestion, reps: next.reps))
            guard workout?.nextSet?.set.weightKg == suggestion else { return }
            appliedSuggestion = AppliedSuggestion(setID: next.id, weightKg: suggestion, previousWeightKg: next.weightKg)
        }
    }

    func undoSuggestedWeight() async {
        await enqueueStep { [self] in
            guard canUndoSuggestedWeight, let applied = appliedSuggestion, let next = workout?.nextSet?.set else { return }
            appliedSuggestion = nil
            await edit(.updateSet(setID: applied.setID, weightKg: applied.previousWeightKg, reps: next.reps))
        }
    }

    /// 表で強調し、下部バーに隠れないよう寄せる行。
    var nextSetID: UUID? {
        workout?.nextSet?.set.id
    }

    /// 今の種目を終えて、下部バーが別の種目を指しているか。
    var isNextAnotherExercise: Bool {
        guard let workout, workout.activeExercise != nil, let next = workout.upcomingExercises.first else { return false }
        return next.id != workout.activeExerciseID
    }

    /// 休憩タイマーは初期値がオフで、設定画面を開かないと存在に気づけない（Issue #78）。記録した後に一度だけ勧める。
    var suggestsRestTimer: Bool {
        !isRestTimerEnabled && (workout?.completedSetCount ?? 0) > 0
    }

    func enableRestTimer() async {
        await dependencies.setRestTimerEnabled.execute(true)
        isRestTimerEnabled = true
        await dependencies.requestNotificationPermission()
    }

    /// 表の入力や提案は、ほかの保存の途中にも届く。isBusy で断ると黙って消えるため、順番に流す。
    private func enqueueStep(_ step: @escaping @MainActor () async -> Void) async {
        let previous = pendingStep
        let current = Task { @MainActor in
            await previous?.value
            await waitUntilIdle()
            await step()
        }
        pendingStep = current
        await current.value
    }

    func recordNext() async {
        let target = nextSetID
        // 直前の提案や表で打った値を保存し終わってから記録する。変えた値が記録に入らないことを防ぐ。
        await pendingStep?.value
        await waitUntilIdle()
        // 続けて押したときに、待つ間に進んだ次のセットまで記録しない。
        guard let set = workout?.nextSet?.set, set.id == target else { return }
        guard let reps = set.reps, set.weightKg != nil || allowsBodyweight(forSetID: set.id) else {
            errorMessage = "Enter the weight and reps as numbers."
            return
        }
        await edit(.completeSet(
            setID: set.id, weightKg: bodyweightAdjusted(set.weightKg, forSetID: set.id), reps: reps, source: .manual
        ))
    }

    func addSetToActiveExercise() async {
        guard let exerciseID = workout?.activeExerciseID ?? exercises.last?.id else { return }
        await edit(.addSet(workoutExerciseID: exerciseID))
    }

    func extendRest() async {
        await perform { workout = try await dependencies.restTimer.extend() }
    }

    func skipRest() async {
        await perform { workout = try await dependencies.restTimer.skip() }
    }

    // MARK: 種目の追加

    /// 種目を加え、まだセットが無ければ予定のセットを1つ置く（前回の1セット目の値が入る）。
    func addExercise(_ exercise: Exercise) async {
        await perform {
            let known = Set(exercises.map(\.id))
            let isRecording = (workout?.completedSetCount ?? 0) > 0
            let recent = recentlyAddedIDs
            workout = try await dependencies.planExercise.add(exerciseID: exercise.id, recentlyAdded: recent)
            if let index = exercises.firstIndex(where: { !known.contains($0.id) }) {
                noteAddition(at: index, recent: recent, isRecording: isRecording)
            }
            try await loadPreviousRecord(for: exercise.id)
        }
        searchText = ""
    }

    /// 足す種目がどの種目の次に入るか。末尾に入るときは、今までどおりの場所なので nil。
    var exerciseBeforeAddition: WorkoutExercise? {
        guard replacingExerciseID == nil,
              let anchor = workout?.exerciseBeforeAddition(recentlyAdded: recentlyAddedIDs),
              anchor.id != exercises.last?.id else { return nil }
        return anchor
    }

    func takeAddition() -> ExerciseAddition? {
        defer { addition = nil }
        return addition
    }

    private func noteAddition(at index: Int, recent: Set<UUID>, isRecording: Bool) {
        let added = exercises[index]
        addition = ExerciseAddition(
            exerciseName: added.exerciseName,
            firstSetID: added.sets.first?.id,
            previousName: index == exercises.count - 1 ? nil : exercises[..<index].last?.exerciseName
        )
        // 記録を始める前の追加は予定なので、始めた後の追加がその後ろに回らないよう覚えない。
        guard isRecording, let activeID = workout?.activeExerciseID, activeID != added.id else { return }
        recentAdditions = RecentAdditions(activeExerciseID: activeID, exerciseIDs: recent.union([added.id]))
    }

    private var recentlyAddedIDs: Set<UUID> {
        guard let recentAdditions, recentAdditions.activeExerciseID == workout?.activeExerciseID else { return [] }
        return recentAdditions.exerciseIDs
    }

    /// 追加シートで種目を選んだとき。入れ替え中なら入れ替え、そうでなければ足す。
    func choose(_ exercise: Exercise) async {
        // 待つ間にシートを閉じても入れ替えが追加に化けないよう、選んだ時点のモードで進める。
        let target = replacingExerciseID
        // 直前の保存が終わる前に選ぶと perform が黙って捨てるため、終わるまで待つ。
        await waitUntilIdle()
        guard let target else {
            await addExercise(exercise)
            return
        }
        await perform {
            workout = try await dependencies.planExercise.replace(target, with: exercise.id)
            noteDrafts[target] = nil
            try await loadPreviousRecord(for: exercise.id)
        }
        if replacingExerciseID == target { replacingExerciseID = nil }
        searchText = ""
    }

    func isInWorkout(_ exercise: Exercise) -> Bool {
        workout?.exercises.contains { $0.exerciseID == exercise.id } == true
    }

    /// 入れ替え先に選べない種目。記録中のほかの種目と重なると、同じ種目が2つになるため。
    func isUnavailableForReplacement(_ exercise: Exercise) -> Bool {
        guard let target = replacingExerciseID else { return false }
        return isInWorkout(exercise) && exercises.first { $0.id == target }?.exerciseID != exercise.id
    }

    /// 追加シートの「新しい種目を作る」。失敗の理由を返し、nil ならフォームを閉じてよい。
    func createAndChoose(
        name: String,
        equipment: Equipment,
        trackingType: TrackingType = .weightAndReps,
        targets: [MuscleTarget]
    ) async -> LocalizedStringResource? {
        await waitUntilIdle()
        errorMessage = nil
        var created: Exercise?
        await perform {
            let added = try await dependencies.addCustomExercise.execute(
                name: name, muscleTargets: targets, equipment: equipment, trackingType: trackingType
            )
            created = added.exercise
            catalog = try await dependencies.getExercises.all()
            onExercisesChanged()
            // 一覧の読み直しに失敗するとエラーのアラートが出るので、知らせは成功してから出す。
            restoredNotice = RestoredExerciseNotice(added, name: added.exercise.displayName(languageCode: languageCode))
        }
        guard let created else {
            // 失敗はフォームの上で伝える。記録画面にも同じアラートを出すと二重になる。
            return takeErrorMessage() ?? ErrorMessages.unexpected
        }
        // 作成は済んでいるのでフォームは閉じ、再送で同じ種目を重ねて作らせない。
        await choose(created)
        return nil
    }

    func finish() async {
        guard !isBusy else { return }
        var finished: Workout?
        // まとめができるまで isBusy を保ち連打を断る。読み直しは isBusy を見ないので別の印で止める。
        isFinishing = true
        defer { isFinishing = false }
        await perform {
            let plan = workout
            let result = try await dependencies.finishWorkout.execute()
            finished = result
            if result.status == .completed {
                workoutBeforeFinish = plan
                routineAdditions = await makeRoutineAdditions(of: result)
                summary = await makeSummary(of: result)
            }
            workout = result
        }
        if let finished, finished.status != .completed {
            isFinished = true
        }
    }

    /// 続きから始めた記録は、セットのチェックをすべて外したあとでも、破棄すると履歴から消える（Issue #124）。
    var discardLosesRecords: Bool {
        guard let workout else { return false }
        return workout.completedSetCount > 0 || workout.isResumed || workout.exercises.contains(where: hasNote)
    }

    /// まとめを閉じて記録画面を下ろす。
    func closeSummary() {
        isFinished = true
    }

    var canShare: Bool {
        workout?.isShareable ?? false
    }

    func makeShare() -> WorkoutShareViewModel? {
        workout.map { WorkoutShareViewModel(workoutID: $0.id, dependencies: dependencies) }
    }

    /// まとめから、終えたばかりのトレーニングの続きに戻る（Issue #124）。
    func resumeFinished() async {
        guard summary != nil, !isFinished, let id = workout?.id else { return }
        await perform {
            workout = try await dependencies.resumeWorkout.execute(id: id, restoring: workoutBeforeFinish)
            summary = nil
            routineAdditions = nil
            workoutBeforeFinish = nil
        }
    }

    func addToRoutine(_ item: RoutineAdditions.Item) async {
        guard let additions = routineAdditions else { return }
        await perform {
            try await dependencies.addExerciseToRoutine.execute(
                exerciseID: item.exerciseID, setCount: item.setCount, to: additions.routineID
            )
            routineAdditions = additions.marking(item.exerciseID)
        }
    }

    /// 次のセットに重量と回数が入っているか（回数のみの種目は回数だけでよい）。
    /// 空のまま記録ボタンを押して失敗させないため、押す前に分かるようにする。
    var canRecordNext: Bool {
        guard let set = workout?.nextSet?.set, set.reps != nil else { return false }
        return set.weightKg != nil || allowsBodyweight(forSetID: set.id)
    }

    /// 記録はもう保存済みなので、履歴が読めなくても自己ベスト抜きのまとめを出し、画面に取り残さない。
    private func makeSummary(of workout: Workout) async -> WorkoutSummary {
        do {
            let earlier = try await dependencies.getCompletedWorkouts.execute(before: workout.startedAt)
            let meanings = try await WorkoutDetailViewModel.weightMeanings(dependencies: dependencies)
            return WorkoutSummary(workout: workout, history: earlier) { meanings[$0] ?? .lifted }
        } catch {
            Self.logger.error("まとめの履歴を読めませんでした: \(error.localizedDescription, privacy: .public)")
            return WorkoutSummary(workout: workout, history: []) { id in
                (catalog + archived).first { $0.id == id }?.weightMeaning ?? .lifted
            }
        }
    }

    /// 記録はもう保存済みなので、ルーティンが読めなくてもまとめは出す。
    private func makeRoutineAdditions(of workout: Workout) async -> RoutineAdditions? {
        do {
            return try await dependencies.getRoutineAdditions.execute(for: workout)
        } catch {
            Self.logger.error("ルーティンに無い種目を調べられませんでした: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func discard() async {
        await perform {
            try await dependencies.discardWorkout.execute()
            noteDrafts = [:]
            workout = nil
            isFinished = true
        }
    }

    // MARK: 内部

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    private func edit(_ edit: WorkoutEdit) async -> Bool {
        await perform {
            workout = try await dependencies.editWorkout.execute(edit)
        }
    }

    private func loadPreviousRecord(for exerciseID: UUID) async throws {
        guard previousRecords[exerciseID] == nil else { return }
        previousRecords[exerciseID] = try await dependencies.getPreviousRecord.execute(exerciseID: exerciseID)
    }

    static func parseWeight(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func parseReps(_ text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces))
    }

    private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Workout")

    private func waitUntilIdle() async {
        while isBusy { await Task.yield() }
    }

    private func takeErrorMessage() -> LocalizedStringResource? {
        defer { errorMessage = nil }
        return errorMessage
    }

    // 処理中の再入を断る。ボタンの連打で同じセットが二重に記録されるのを防ぐ。
    @discardableResult
    private func perform(_ operation: () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await operation()
            return true
        } catch {
            errorMessage = ErrorMessages.message(for: error)
            return false
        }
    }
}

/// 足した種目の知らせ。末尾に入ったときは previousName が nil。
struct ExerciseAddition: Equatable {
    let exerciseName: String
    let firstSetID: UUID?
    let previousName: String?
}

private struct RecentAdditions {
    let activeExerciseID: UUID
    let exerciseIDs: Set<UUID>
}

private struct AppliedSuggestion {
    let setID: UUID
    let weightKg: Double
    let previousWeightKg: Double?
}

enum WorkoutBarState: Equatable {
    /// まだ種目もセットも無い。
    case empty
    case next(NextSet)
    case rest(RestTimer)
    /// 予定のセットがすべて終わった。
    case allDone
    /// セットが1つも無い種目が残っている（予定を消した・入れ替えに失敗したなど）。
    case noSets(WorkoutExercise)
}

private extension MuscleGroup {
    var sortKey: Int {
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }
}

import SwiftUI

/// トレーニング中画面。種目ごとの表で、予定のセットにチェックを入れて記録する（設計書 3.3）。
/// 休憩タイマーは Phase 3（設計書 5 章）。
struct ActiveWorkoutView: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingExercise = false
    @State private var addition: ExerciseAddition?
    @State private var isChoosingExercise = false
    @State private var choice: ExerciseChoice?
    /// 選択シートが閉じ切ってから動かす。開いたままだと、追加シートが出ず、一覧の寄せも見えない。
    @State private var scrollTarget: UUID?
    @State private var isConfirmingFinish = false
    @State private var isConfirmingDiscard = false
    @FocusState private var focusedField: SetField?
    @State private var noteToFocus: UUID?
    /// 入れ替えるとメモが消える種目。確かめてから入れ替えの一覧を出す。
    @State private var exerciseLosingNote: WorkoutExercise?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let summary = viewModel.summary {
            WorkoutSummaryView(
                summary: summary,
                isBusy: viewModel.isBusy,
                onClose: viewModel.closeSummary,
                onResume: resumeFinished,
                canShare: viewModel.canShare,
                makeShare: viewModel.makeShare,
                routineAdditions: viewModel.routineAdditions,
                onAddToRoutine: { item in Task { await viewModel.addToRoutine(item) } }
            )
                .errorAlert($viewModel.errorMessage)
                .onChange(of: viewModel.isFinished) { _, finished in
                    if finished { dismiss() }
                }
        } else {
            recordingView
        }
    }

    private var recordingView: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(viewModel.exercises.enumerated()), id: \.element.id) { index, exercise in
                        exerciseSection(exercise, number: index + 1, proxy: proxy)
                    }
                    Section {
                        Button("Add Exercise", systemImage: "plus") { isAddingExercise = true }
                            .frame(minHeight: Layout.minTapTarget)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: viewModel.nextSetID) { previous, id in
                    guard let id, focusedField == nil else { return }
                    // 初回の中央寄せで画面内に収まっていた種目名まで隠れるため、復帰時は必要な分だけ動かす。
                    guard previous != nil else { return proxy.scrollTo(id) }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: .center) }
                }
                // 次のセットが変わらない追加では上の寄せが動かず、足した種目が画面の外に入って見失う。
                .onChange(of: addition) { _, addition in
                    guard let id = addition?.firstSetID else { return }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: .center) }
                }
                .onChange(of: scrollTarget) { _, id in
                    guard let id else { return }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: .center) }
                    scrollTarget = nil
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.liftraBackground)
            .navigationTitle(viewModel.workout?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) { bottomInset }
            .sheet(isPresented: $isChoosingExercise, onDismiss: choosingSheetDismissed) {
                ChooseExerciseSheet(
                    viewModel: viewModel,
                    onChoose: choose,
                    onShow: { close(choosing: .show($0)) },
                    onAddExercise: { close(choosing: .addNew) }
                )
            }
            // 入れ替えの途中で閉じたら、次に開いたときは普通の追加に戻す。
            .sheet(isPresented: $isAddingExercise, onDismiss: addingSheetDismissed) {
                AddExerciseSheet(viewModel: viewModel)
            }
            .onChange(of: isAddingExercise) { _, isPresented in
                // 保存を待つ間にシートを閉じると受け取り損ねる。次に閉じたときに古い知らせを出さない。
                if isPresented { _ = viewModel.takeAddition() }
            }
            .alert("Discard this workout?", isPresented: $isConfirmingDiscard) {
                Button("Discard", role: .destructive) { Task { await viewModel.discard() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                if loggedSetCount == 0, viewModel.workout?.isResumed != true {
                    Text("The notes you wrote will also be deleted. This can't be undone.")
                } else if loggedSetCount == 0 {
                    Text("No sets are left, so this workout will be removed from your history.")
                } else if viewModel.workout?.isResumed == true {
                    Text("All \(loggedSetCount) sets will be deleted, including the ones you had already saved. This can't be undone.")
                } else {
                    Text("The \(loggedSetCount) sets you logged will also be deleted. This can't be undone.")
                }
            }
            .alert(
                "Swap this exercise?",
                isPresented: Binding(get: { exerciseLosingNote != nil }, set: { if !$0 { exerciseLosingNote = nil } }),
                presenting: exerciseLosingNote
            ) { exercise in
                Button("Swap Exercise", role: .destructive) { startSwapping(exercise) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Today's note will be deleted when you swap.")
            }
            .errorAlert($viewModel.errorMessage)
            .restoredExerciseAlert($viewModel.restoredNotice, isSuspended: isAddingExercise)
        }
        // 下部バーは入力中に外すため、休憩終了の知らせはいつも残るこちらに付ける。
        .modifier(RestEndFeedback(endsAt: viewModel.workout?.rest?.endsAt))
        .task {
            await viewModel.load()
            await viewModel.requestNotificationPermission()
        }
        .onReceive(NotificationCenter.default.publisher(for: .liftraActiveWorkoutChanged)) { _ in
            Task { await viewModel.reloadWorkout() }
        }
        .onChange(of: focusedField) { previous, _ in
            guard case .note(let id) = previous else { return }
            Task { await viewModel.saveNote(for: id) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            Task { await viewModel.saveNoteDrafts(endsEditing: false) }
        }
        .onChange(of: viewModel.isFinished) { _, finished in
            if finished { dismiss() }
        }
    }

    private func resumeFinished() {
        Task {
            await viewModel.resumeFinished()
            // まとめが丸ごと記録画面に戻るため、VoiceOver の位置が消えたボタンに取り残されないように知らせる。
            if viewModel.summary == nil { AccessibilityNotification.ScreenChanged(nil).post() }
        }
    }

    private func requestSwap(_ exercise: WorkoutExercise) {
        if viewModel.hasNote(exercise) {
            exerciseLosingNote = exercise
        } else {
            startSwapping(exercise)
        }
    }

    private func startSwapping(_ exercise: WorkoutExercise) {
        viewModel.replacingExerciseID = exercise.id
        isAddingExercise = true
    }

    private func editNote(of exercise: WorkoutExercise) {
        if viewModel.noteDrafts[exercise.id] != nil {
            focusedField = .note(exercise.id)
            return
        }
        noteToFocus = exercise.id
        viewModel.beginNote(for: exercise)
    }

    /// 書きかけのメモを保存できなければ、文字を失わないよう画面に残る。
    private func minimize() {
        Task {
            if await viewModel.saveNoteDrafts() { dismiss() }
        }
    }

    private func addingSheetDismissed() {
        viewModel.replacingExerciseID = nil
        addition = viewModel.takeAddition()
        guard let addition else { return }
        if let previous = addition.previousName {
            announce("Added \(addition.exerciseName) after \(previous)")
        } else {
            announce("Added \(addition.exerciseName) at the end")
        }
    }

    private func choose(_ exercise: WorkoutExercise) {
        Task {
            // 失敗の知らせはシートの上には出ないため、選べなくても閉じる。
            close(choosing: await viewModel.select(exercise) ? .selected(exercise) : nil)
        }
    }

    private func close(choosing choice: ExerciseChoice?) {
        self.choice = choice
        isChoosingExercise = false
    }

    private func choosingSheetDismissed() {
        defer { choice = nil }
        switch choice {
        case .selected(let exercise):
            scrollTarget = viewModel.nextSetID
            announce("\(exercise.exerciseName) is now the current exercise")
        case .show(let exercise):
            scrollTarget = exercise.sets.first?.id
        case .addNew:
            isAddingExercise = true
        case nil:
            break
        }
    }

    private func moveToNext(_ exercise: WorkoutExercise) async {
        guard await viewModel.moveToNext(exercise) else { return }
        announce("\(exercise.exerciseName) is up next")
    }

    private func moveToLast(_ exercise: WorkoutExercise) async {
        guard await viewModel.moveToLast(exercise) else { return }
        announce("\(exercise.exerciseName) will be done last")
    }

    private func announce(_ message: LocalizedStringResource) {
        var announcement = AttributedString(localized: message)
        // シートやメニューが閉じた直後は、戻った先の読み上げに消されるため優先させる。
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }

    private var loggedSetCount: Int {
        viewModel.workout?.completedSetCount ?? 0
    }

    private var unfinishedSetCount: Int {
        viewModel.workout?.unfinishedSetCount ?? 0
    }

    private var losesNotesOnFinish: Bool {
        viewModel.workout?.losesNotesOnFinish == true
    }

    /// 終える操作は毎回なので1手にする。終えると失うものがあるときだけ確かめる（Issue #109・#145）。
    private func requestFinish() {
        Task {
            guard await viewModel.saveNoteDrafts() else { return }
            if viewModel.workout?.needsFinishConfirmation == false {
                await viewModel.finish()
            } else {
                isConfirmingFinish = true
            }
        }
    }

    /// 消えて困る記録があるときだけ、もう一度確かめる。
    private func requestDiscard() {
        if viewModel.discardLosesRecords {
            isConfirmingDiscard = true
        } else {
            Task { await viewModel.discard() }
        }
    }

    /// 入力中はキーボードの真上に「完了」の帯を、それ以外は下部バーを出す。
    /// キーボードのツールバー（.keyboard）は表示されないことがあり、閉じる手段が無くなった。外付けキーボードで
    /// 画面のキーボードが隠れても焦点は残るため、帯を出し続けて下部バーへ戻る道を残す。
    @ViewBuilder
    private var bottomInset: some View {
        if focusedField != nil {
            HStack {
                Spacer()
                Button("Done") { focusedField = nil }
                    .buttonStyle(.liftraInk)
                    .fixedSize()
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .background(.bar)
        } else if viewModel.workout != nil {
            WorkoutBottomBar(
                viewModel: viewModel,
                onChooseExercise: { isChoosingExercise = true },
                onAddExercise: { isAddingExercise = true },
                onFinish: requestFinish
            )
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Minimize", systemImage: "chevron.down", action: minimize)
        }
        // 破棄は滅多に使わず取り消せないので、毎回押す「終了」から離してメニューの奥に置く。
        ToolbarItem(placement: .topBarLeading) {
            Menu("More", systemImage: "ellipsis") {
                Button("Discard Workout", systemImage: "trash", role: .destructive, action: requestDiscard)
            }
            .disabled(viewModel.isBusy)
        }
        ToolbarItem(placement: .principal) {
            if let workout = viewModel.workout {
                VStack(spacing: 1) {
                    Text(workout.name)
                        .font(.headline)
                        .lineLimit(1)
                    // 予定の合計は出さない。多めに入れた種目から選ぶ人には、終わらない残りに見える（Issue #145）。
                    if !workout.exercises.isEmpty && !dynamicTypeSize.isAccessibilitySize {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.liftraVoiceText)
                            Text(RestMessages.done(workout))
                        }
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                        .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            // 独自の面を描くと、ツールバーが付けるガラスの枠と二重になる。標準の目立つボタンに色だけ渡す。
            Button(action: requestFinish) {
                Text("Finish")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.liftraOnPrimary)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.liftraInk)
            // セット行の入力は焦点が外れたときに保存するため、入力中に終えると打ち直した値が残らない。
            .disabled(viewModel.isBusy || focusedField != nil)
            // 吹き出しの矢印が「終了」を指すよう、このボタンに付ける。
            .confirmationDialog("Finish this workout?", isPresented: $isConfirmingFinish, titleVisibility: .visible) {
                Button("Finish") { Task { await viewModel.finish() } }
                Button("Keep Going", role: .cancel) {}
            } message: {
                // 1セットも記録していなければ、終了してもトレーニング自体が履歴に残らない。
                if loggedSetCount == 0, viewModel.workout?.isResumed == true {
                    Text("No sets are left, so this workout will be removed from your history.")
                } else if loggedSetCount == 0 {
                    Text("No sets logged yet. This workout won't be saved.")
                } else if unfinishedSetCount == 0 {
                    Text("Notes on exercises with no completed sets won't be saved.")
                } else if losesNotesOnFinish {
                    Text("\(unfinishedSetCount) sets are left in exercises you started. They won't be saved.")
                        + Text(verbatim: "\n")
                        + Text("Notes on exercises with no completed sets won't be saved.")
                } else {
                    Text("\(unfinishedSetCount) sets are left in exercises you started. They won't be saved.")
                }
            }
        }
    }

    private func exerciseSection(_ exercise: WorkoutExercise, number: Int, proxy: ScrollViewProxy) -> some View {
        Section {
            ExerciseNoteRow(
                exercise: exercise,
                draft: viewModel.noteDrafts[exercise.id],
                previousNote: viewModel.previousNote(for: exercise),
                focus: $focusedField,
                exerciseToFocus: $noteToFocus,
                onEdit: { editNote(of: exercise) },
                onChange: { viewModel.changeNote($0, for: exercise.id) },
                onDelete: { Task { await viewModel.deleteNote(for: exercise.id) } },
                // 書くうちに欄が伸びても List は寄せ直さず、打っている行が「完了」の帯に隠れる。
                // 高さが変わった時点では行がまだ古い高さで、焦点も当たっていないことがあるため、次の回に見て動かす。
                onResize: {
                    Task {
                        guard focusedField == .note(exercise.id) else { return }
                        proxy.scrollTo(SetField.note(exercise.id), anchor: .bottom)
                    }
                }
            )
            .id(SetField.note(exercise.id))
            if !dynamicTypeSize.isAccessibilitySize {
                SetTableHeader()
            }
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                SetTableRow(
                    workoutSet: set,
                    revision: viewModel.revision,
                    label: label(for: set, at: index, in: exercise),
                    number: workingNumber(at: index, in: exercise),
                    previous: viewModel.previousSet(for: exercise, at: index),
                    isNext: set.id == viewModel.nextSetID,
                    allowsBodyweight: viewModel.allowsBodyweight(exercise),
                    showsEstimate: viewModel.showsEstimate(of: set, in: exercise),
                    focus: $focusedField,
                    onSetType: { type in Task { await viewModel.setType(type, of: set) } },
                    onDelete: { Task { await viewModel.remove(set) } },
                    onComplete: { weight, reps in Task { await viewModel.complete(set, weightText: weight, repsText: reps) } },
                    onUncomplete: { Task { await viewModel.uncomplete(set) } },
                    onCommit: { weight, reps in Task { await viewModel.updateValues(set, weightText: weight, repsText: reps) } }
                )
                .id(set.id)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    // アプリ全体の tint（ダークでは白）が削除ボタンの地に効き、白地に白字になるため赤を明示する。
                    Button("Delete", role: .destructive) { Task { await viewModel.remove(set) } }
                        .tint(.red)
                }
            }
            Button("Add Set", systemImage: "plus") { Task { await viewModel.addSet(to: exercise) } }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Layout.minTapTarget)
                .disabled(viewModel.isBusy)
        } header: {
            ExerciseHeader(
                exercise: exercise,
                number: number,
                catalogEntry: viewModel.catalogEntry(for: exercise),
                isActive: exercise.id == viewModel.workout?.activeExerciseID,
                hasNote: viewModel.hasNote(exercise),
                showsRest: viewModel.isRestTimerEnabled,
                onMoveToNext: viewModel.canMoveToNext(exercise) ? { Task { await moveToNext(exercise) } } : nil,
                onMoveToLast: viewModel.canMoveToLast(exercise) ? { Task { await moveToLast(exercise) } } : nil,
                onMoveUp: { Task { await viewModel.move(exercise, by: -1) } },
                onMoveDown: { Task { await viewModel.move(exercise, by: 1) } },
                onRemove: { Task { await viewModel.remove(exercise) } },
                onEditNote: { editNote(of: exercise) },
                onSwap: { requestSwap(exercise) },
                onRestChange: { seconds in Task { await viewModel.setRest(seconds, for: exercise) } },
                onTrackingTypeChange: { type in Task { await viewModel.setTrackingType(type, for: exercise) } }
            )
        } footer: {
            if AdsConfiguration.showsRecordingAd(afterExercise: number) {
                // 行に置くと List が角を丸く切り抜いて広告が欠けるため、フッターに置く。
                BannerAdSection(maxHeight: 50, reservesSpace: true)
                    .listRowInsets(EdgeInsets())
            }
        }
    }

    /// セット番号はウォームアップを数えない（ウォームアップは「W」）。
    private func label(for set: WorkoutSet, at index: Int, in exercise: WorkoutExercise) -> String {
        guard set.setType != .warmup else { return "W" }
        return String(exercise.sets.prefix(index + 1).filter { $0.setType != .warmup }.count)
    }

    private func workingNumber(at index: Int, in exercise: WorkoutExercise) -> Int {
        exercise.sets.prefix(index + 1).filter { $0.setType != .warmup }.count
    }
}

/// 選択シートで押したもの。シートが閉じてから実行する。
private enum ExerciseChoice {
    case selected(WorkoutExercise)
    case show(WorkoutExercise)
    case addNew
}

private struct ExerciseHeader: View {
    let exercise: WorkoutExercise
    let number: Int
    let catalogEntry: Exercise?
    let isActive: Bool
    /// 書きかけも含む。
    let hasNote: Bool
    let showsRest: Bool
    /// nil なら、もうその位置にあるので出さない。
    let onMoveToNext: (() -> Void)?
    let onMoveToLast: (() -> Void)?
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void
    let onEditNote: () -> Void
    let onSwap: () -> Void
    let onRestChange: (Int) -> Void
    let onTrackingTypeChange: (TrackingType) -> Void
    @State private var isConfirmingRemove = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.s) {
                        Text(verbatim: String(format: "%02d", number))
                            .font(.headline.weight(.heavy).italic().monospacedDigit())
                            .foregroundStyle(isActive ? Color.liftraVoiceText : Color.liftraSecondaryText)
                        if isActive {
                            Text("Current exercise")
                                .font(.caption.bold())
                                .foregroundStyle(Color.liftraVoiceText)
                        }
                    }
                    Text(exercise.exerciseName)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Color.primary)
                    if let catalogEntry {
                        ExerciseCaption(exercise: catalogEntry)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityActions {
                    noteButton
                    moveButtons
                }
                // 見出しの読み上げを長くしないよう、メモは見出しのまとまりの外に置く。
                if let note = catalogEntry?.note {
                    Label("Exercise Note: \(note)", systemImage: "note.text")
                        .font(.footnote)
                        .foregroundStyle(Color.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                }
                if showsRest {
                    restMenu
                }
            }
            .textCase(nil)
            Spacer()
            Menu {
                noteButton
                Divider()
                moveButtons
                Button("Move Up", systemImage: "arrow.up", action: onMoveUp)
                Button("Move Down", systemImage: "arrow.down", action: onMoveDown)
                // 記録したセットは元の種目の記録なので、ある間は入れ替えを出さない。
                if exercise.completedSets.isEmpty {
                    Button("Swap Exercise", systemImage: "arrow.left.arrow.right", action: onSwap)
                }
                // 荷重懸垂のように、同じ種目でも重さを付けるかは人による（Issue #111）。
                if let trackingType = catalogEntry?.trackingType, trackingType.isSwitchable {
                    Picker(selection: Binding(get: { trackingType }, set: onTrackingTypeChange)) {
                        ForEach(TrackingType.switchable, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    } label: {
                        Label("Tracking", systemImage: "scalemass")
                    }
                    .pickerStyle(.menu)
                }
                // 誤って押しても予定のセットごと消えないよう、記録の有無にかかわらず確かめる。
                Button("Remove Exercise", systemImage: "trash", role: .destructive) { isConfirmingRemove = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                    .background(Color.liftraSurface, in: Circle())
                    .contentShape(.circle)
            }
            .accessibilityLabel(Text("Exercise options"))
            .confirmationDialog("Remove this exercise?", isPresented: $isConfirmingRemove, titleVisibility: .visible) {
                if exercise.completedSets.isEmpty {
                    Button("Remove Exercise", role: .destructive, action: onRemove)
                } else {
                    Button("Remove with Logged Sets", role: .destructive, action: onRemove)
                }
            } message: {
                if exercise.completedSets.isEmpty {
                    Text(hasNote ? "Its planned sets and today's note will be removed too." : "Its planned sets will be removed too.")
                } else if hasNote {
                    Text("The sets you logged and today's note will also be deleted.")
                } else {
                    Text("The \(exercise.completedSets.count) sets you logged will also be deleted.")
                }
            }
        }
        .padding(.top, Spacing.s)
    }

    private var noteButton: some View {
        Button(hasNote ? "Edit Today's Note" : "Add Today's Note", systemImage: "square.and.pencil", action: onEditNote)
    }

    @ViewBuilder
    private var moveButtons: some View {
        if let onMoveToNext {
            Button("Do Next", systemImage: "text.line.first.and.arrowtriangle.forward", action: onMoveToNext)
        }
        if let onMoveToLast {
            Button("Do Last", systemImage: "arrow.down.to.line", action: onMoveToLast)
        }
    }

    private var restMenu: some View {
        Menu {
            Picker("Rest", selection: Binding(get: { exercise.restSeconds }, set: onRestChange)) {
                ForEach(Self.choices(including: exercise.restSeconds), id: \.self) { seconds in
                    Text(Self.format(seconds)).tag(seconds)
                }
            }
        } label: {
            Label("Rest \(Self.format(exercise.restSeconds))", systemImage: "timer")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .frame(minHeight: Layout.minTapTarget)
        }
        .accessibilityHint(Text("Also used next time for this exercise."))
    }

    /// 選択肢に無い時間（同梱データや以前の値）も、今の値として選べる形で残す。
    private static func choices(including current: Int) -> [Int] {
        Array(Set(RestTimer.presetSeconds + [current])).sorted()
    }

    private static func format(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

private struct AddExerciseSheet: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isCreating = false

    private var isReplacing: Bool {
        viewModel.replacingExerciseID != nil
    }

    var body: some View {
        NavigationStack {
            List {
                if let previous = viewModel.exerciseBeforeAddition {
                    Text("Will be added after \(previous.exerciseName)")
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                }
                if !viewModel.targetMuscles.isEmpty && viewModel.searchText.isEmpty {
                    Toggle("Show all exercises", isOn: $viewModel.showsAllExercises)
                }
                // 一覧に無い種目は、検索しなくても作れることが分かるよう常に出す。
                Button { isCreating = true } label: {
                    if viewModel.canCreateFromSearch {
                        Label("Create “\(viewModel.searchText)”", systemImage: "plus.circle.fill")
                    } else {
                        Label("Create New Exercise", systemImage: "plus.circle.fill")
                    }
                }
                ForEach(viewModel.searchResults) { exercise in
                    row(exercise)
                }
            }
            .searchable(text: $viewModel.searchText, prompt: Text("Search exercises"))
            .navigationTitle(isReplacing ? Text("Swap Exercise") : Text("Add Exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
            .sheet(isPresented: $isCreating) {
                NewExerciseForm(initialName: viewModel.searchText) { draft in
                    let failure = await viewModel.createAndChoose(
                        name: draft.name, equipment: draft.equipment, trackingType: draft.trackingType, targets: draft.targets
                    )
                    if failure == nil { dismiss() }
                    return failure
                }
            }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        let isAdded = viewModel.isInWorkout(exercise)
        return Button {
            Task {
                await viewModel.choose(exercise)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.displayName(of: exercise))
                        .foregroundStyle(Color.primary)
                    ExerciseCaption(exercise: exercise)
                }
                .opacity(viewModel.isUnavailableForReplacement(exercise) ? 0.4 : 1)
                Spacer()
                if isAdded {
                    Label("Added", systemImage: "checkmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .disabled(viewModel.isUnavailableForReplacement(exercise))
        .accessibilityHint(rowHint(exercise, isAdded: isAdded))
    }

    private func rowHint(_ exercise: Exercise, isAdded: Bool) -> Text {
        if viewModel.isUnavailableForReplacement(exercise) {
            return Text("Already in this workout, so it can’t be the replacement.")
        }
        return isAdded && !isReplacing ? Text("Already in this workout. Opens it.") : Text(verbatim: "")
    }
}

import SwiftUI

/// トレーニング中画面。種目ごとの表で、予定のセットにチェックを入れて記録する（設計書 3.3）。
/// 休憩タイマーは Phase 3（設計書 5 章）。
struct ActiveWorkoutView: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingExercise = false
    @State private var isConfirmingFinish = false
    @State private var isConfirmingDiscard = false
    @FocusState private var focusedField: SetField?

    var body: some View {
        NavigationStack {
            List {
                ForEach(viewModel.exercises) { exercise in
                    exerciseSection(exercise)
                }
                Section {
                    Button("Add Exercise", systemImage: "plus") { isAddingExercise = true }
                        .frame(minHeight: Layout.minTapTarget)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.liftraBackground)
            .navigationTitle(viewModel.workout?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) {
                // 数字キーボードを開いている間は、バーがキーボードの上に押し上げられて表を隠すため出さない。
                if viewModel.workout != nil && focusedField == nil {
                    WorkoutBottomBar(
                        viewModel: viewModel,
                        onAddExercise: { isAddingExercise = true },
                        onFinish: { isConfirmingFinish = true }
                    )
                }
            }
            .sheet(isPresented: $isAddingExercise) {
                AddExerciseSheet(viewModel: viewModel)
            }
            .alert("Discard this workout?", isPresented: $isConfirmingDiscard) {
                Button("Discard", role: .destructive) { Task { await viewModel.discard() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The \(loggedSetCount) sets you logged will also be deleted. This can't be undone.")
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
        .onChange(of: viewModel.isFinished) { _, finished in
            if finished { dismiss() }
        }
    }

    private var loggedSetCount: Int {
        viewModel.workout?.completedSetCount ?? 0
    }

    /// 消えて困る記録があるときだけ、もう一度確かめる。
    private func requestDiscard() {
        if loggedSetCount == 0 {
            Task { await viewModel.discard() }
        } else {
            isConfirmingDiscard = true
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Minimize", systemImage: "chevron.down") { dismiss() }
        }
        ToolbarItem(placement: .principal) {
            if let workout = viewModel.workout {
                Text(workout.name)
                    .font(.headline)
                    .lineLimit(1)
            }
        }
        // 数字キーボードには閉じるキーが無いため、キーボードの上に「完了」を出す。
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focusedField = nil }
        }
        ToolbarItem(placement: .topBarTrailing) {
            // 独自の面を描くと、ツールバーが付けるガラスの枠と二重になる。標準の目立つボタンに色だけ渡す。
            Button { isConfirmingFinish = true } label: {
                Text("Finish")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.liftraOnPrimary)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.liftraInk)
            .disabled(viewModel.isBusy)
            // 吹き出しの矢印が「終了」を指すよう、このボタンに付ける。下部バーの「終了」からもここが開く。
            .confirmationDialog("Finish this workout?", isPresented: $isConfirmingFinish, titleVisibility: .visible) {
                Button("Save and Finish") { Task { await viewModel.finish() } }
                Button("Discard Workout", role: .destructive, action: requestDiscard)
            } message: {
                Text("\(loggedSetCount) sets logged. Sets you didn't complete won't be saved.")
            }
        }
    }

    private func exerciseSection(_ exercise: WorkoutExercise) -> some View {
        Section {
            SetTableHeader()
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { index, set in
                SetTableRow(
                    workoutSet: set,
                    revision: viewModel.revision,
                    label: label(for: set, at: index, in: exercise),
                    number: workingNumber(at: index, in: exercise),
                    previous: viewModel.previousSet(for: exercise, at: index),
                    focus: $focusedField,
                    onSetType: { type in Task { await viewModel.setType(type, of: set) } },
                    onDelete: { Task { await viewModel.remove(set) } },
                    onComplete: { weight, reps in Task { await viewModel.complete(set, weightText: weight, repsText: reps) } },
                    onUncomplete: { Task { await viewModel.uncomplete(set) } },
                    onCommit: { weight, reps in Task { await viewModel.updateValues(set, weightText: weight, repsText: reps) } }
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("Delete", role: .destructive) { Task { await viewModel.remove(set) } }
                }
            }
            Button("Add Set", systemImage: "plus") { Task { await viewModel.addSet(to: exercise) } }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Layout.minTapTarget)
                .disabled(viewModel.isBusy)
        } header: {
            ExerciseHeader(
                exercise: exercise,
                catalogEntry: viewModel.catalogEntry(for: exercise),
                isActive: exercise.id == viewModel.workout?.activeExerciseID,
                showsRest: viewModel.isRestTimerEnabled,
                onMoveUp: { Task { await viewModel.move(exercise, by: -1) } },
                onMoveDown: { Task { await viewModel.move(exercise, by: 1) } },
                onRemove: { Task { await viewModel.remove(exercise) } },
                onRestChange: { seconds in Task { await viewModel.setRest(seconds, for: exercise) } }
            )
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

enum SetField: Hashable {
    case weight(UUID)
    case reps(UUID)
}

private enum SetColumn {
    static let set: CGFloat = 40
    static let weight: CGFloat = 72
    static let reps: CGFloat = 56
    static let check: CGFloat = Layout.minTapTarget
}

private struct SetTableHeader: View {
    var body: some View {
        HStack(spacing: Spacing.s) {
            Text("Set").lineLimit(1).minimumScaleFactor(0.6).frame(width: SetColumn.set, alignment: .leading)
            Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
            Text("kg").frame(width: SetColumn.weight)
            Text("Reps").frame(width: SetColumn.reps)
            Image(systemName: "checkmark").frame(width: SetColumn.check)
        }
        .font(.caption.weight(.semibold))
        .textCase(.uppercase)
        .foregroundStyle(Color.liftraSecondaryText)
        .accessibilityHidden(true)
    }
}

private struct SetTableRow: View {
    let workoutSet: WorkoutSet
    let revision: Int
    let label: String
    let number: Int
    let previous: WorkoutSet?
    var focus: FocusState<SetField?>.Binding
    let onSetType: (SetType) -> Void
    let onDelete: () -> Void
    let onComplete: (String, String) -> Void
    let onUncomplete: () -> Void
    let onCommit: (String, String) -> Void

    @State private var weightText = ""
    @State private var repsText = ""

    private var isDone: Bool { workoutSet.completedAt != nil }

    /// この行の重量か回数の欄を編集中か。
    private var isEditing: Bool {
        focus.wrappedValue == .weight(workoutSet.id) || focus.wrappedValue == .reps(workoutSet.id)
    }

    private func commitIfChanged() {
        let saved = (workoutSet.weightKg.map(SetMessages.weightText) ?? "", workoutSet.reps.map(String.init) ?? "")
        guard (weightText, repsText) != saved else { return }
        onCommit(weightText, repsText)
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Menu {
                Picker("Set Type", selection: Binding(get: { workoutSet.setType }, set: onSetType)) {
                    ForEach(SetType.menuOrder, id: \.self) { type in
                        Text(type.menuTitle).tag(type)
                    }
                }
                Button("Delete Set", systemImage: "trash", role: .destructive, action: onDelete)
            } label: {
                SetTypeChip(number: number, type: workoutSet.setType)
                    .frame(width: SetColumn.set, height: Layout.minTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(Text("Choose the set type or delete the set."))

            Text(previous.flatMap(Self.shortText) ?? "—")
                .font(.liftraNumber(.subheadline, weight: .regular))
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            numberField($weightText, keyboard: .decimalPad, field: .weight(workoutSet.id), width: SetColumn.weight, label: "Weight (kg)")
            numberField($repsText, keyboard: .numberPad, field: .reps(workoutSet.id), width: SetColumn.reps, label: "Reps")

            Button {
                isDone ? onUncomplete() : onComplete(weightText, repsText)
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isDone ? Color.liftraInk : Color.liftraSecondaryText)
                    .frame(width: SetColumn.check, height: Layout.minTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? Text("Set \(label) completed") : Text("Complete set \(label)"))
        }
        .listRowBackground(isDone ? Color.liftraInk.opacity(0.12) : Color.liftraSurface)
        .onAppear { if !isEditing { syncFromSet() } }
        // 保存値の重量・回数が変わったときだけ表示を合わせる。種類の切り替えなどで入力途中の値を消さないため。
        .onChange(of: workoutSet.weightKg) { _, _ in syncFromSet() }
        .onChange(of: workoutSet.reps) { _, _ in syncFromSet() }
        .onChange(of: revision) { _, _ in syncFromSet() }
        // 入力欄から離れたら保存する。完了済みの行の修正も、予定の行の入力も失われないように。
        .onChange(of: isEditing) { wasEditing, editing in
            if wasEditing && !editing { commitIfChanged() }
        }
    }

    private func numberField(
        _ text: Binding<String>,
        keyboard: UIKeyboardType,
        field: SetField,
        width: CGFloat,
        label: LocalizedStringResource
    ) -> some View {
        TextField(String(localized: label), text: text)
            .keyboardType(keyboard)
            .focused(focus, equals: field)
            .multilineTextAlignment(.center)
            .font(.liftraNumber(.body, weight: .bold))
            // 列幅が固定なので、大きい文字では「1…」と切れて重さが読めなくなる。下部バーが大きく出すので上限を設ける。
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .minimumScaleFactor(0.6)
            .frame(width: width, height: Layout.minTapTarget)
            .background(Color.liftraBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel(Text(label))
    }

    private func syncFromSet() {
        weightText = workoutSet.weightKg.map(SetMessages.weightText) ?? ""
        repsText = workoutSet.reps.map(String.init) ?? ""
    }

    private static func shortText(_ set: WorkoutSet) -> String? {
        guard let weight = set.weightKg, let reps = set.reps else { return nil }
        return "\(SetMessages.weightText(weight)) × \(reps)"
    }
}

private struct ExerciseHeader: View {
    let exercise: WorkoutExercise
    let catalogEntry: Exercise?
    let isActive: Bool
    let showsRest: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void
    let onRestChange: (Int) -> Void
    @State private var isConfirmingRemove = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 外すと記録済みのセットも消えるので、記録があるときだけ確かめる。
    private func requestRemove() {
        if exercise.completedSets.isEmpty {
            onRemove()
        } else {
            isConfirmingRemove = true
        }
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    // List の見出しは文字色を薄くするため、相対指定の .primary では灰色のままになる。
                    Text(exercise.exerciseName)
                        .font(.title3.bold())
                        .foregroundStyle(Color.primary)
                    if let catalogEntry {
                        Text("\(Text(catalogEntry.primaryMuscle?.displayName ?? catalogEntry.muscleGroup.displayName)) · \(Text(catalogEntry.equipment.displayName))")
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                // 見出しの読み上げを長くしないよう、メモは見出しのまとまりの外に置く。
                if let note = catalogEntry?.note {
                    Label(note, systemImage: "note.text")
                        .font(.footnote)
                        .foregroundStyle(Color.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Note: \(note)"))
                }
                if showsRest {
                    restMenu
                }
            }
            .textCase(nil)
            Spacer()
            if isActive {
                Image(systemName: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.liftraInk)
                    .padding(.top, Spacing.s)
                    .accessibilityLabel(Text("Current exercise"))
            }
            Menu {
                Button("Move Up", systemImage: "arrow.up", action: onMoveUp)
                Button("Move Down", systemImage: "arrow.down", action: onMoveDown)
                Button("Remove Exercise", systemImage: "trash", role: .destructive, action: requestRemove)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
            }
            .accessibilityLabel(Text("Exercise options"))
            .confirmationDialog("Remove this exercise?", isPresented: $isConfirmingRemove, titleVisibility: .visible) {
                Button("Remove with Logged Sets", role: .destructive, action: onRemove)
            } message: {
                Text("The \(exercise.completedSets.count) sets you logged will also be deleted.")
            }
        }
        .padding(.top, Spacing.s)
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

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.targetMuscles.isEmpty && viewModel.searchText.isEmpty {
                    Toggle("Show all exercises", isOn: $viewModel.showsAllExercises)
                }
                if viewModel.canCreateFromSearch {
                    Button {
                        Task {
                            await viewModel.createAndAddExercise()
                            dismiss()
                        }
                    } label: {
                        Label("Create “\(viewModel.searchText)”", systemImage: "plus.circle.fill")
                    }
                }
                ForEach(viewModel.searchResults) { exercise in
                    Button {
                        Task {
                            await viewModel.addExercise(exercise)
                            dismiss()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.displayName(of: exercise))
                                .foregroundStyle(Color.primary)
                            Text("\(Text(exercise.muscleGroup.displayName)) · \(Text(exercise.equipment.displayName))")
                                .font(.footnote)
                                .foregroundStyle(Color.liftraSecondaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                }
            }
            .searchable(text: $viewModel.searchText, prompt: Text("Search exercises"))
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
    }
}

private extension SetType {
    static let menuOrder: [SetType] = [.normal, .warmup, .dropSet, .failure]

    var menuTitle: LocalizedStringResource {
        switch self {
        case .normal: "Normal"
        case .warmup: "Warm-up"
        case .dropSet: "Drop Set"
        case .failure: "To Failure"
        }
    }
}

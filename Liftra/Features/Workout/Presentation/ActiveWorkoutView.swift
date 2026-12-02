import SwiftUI

/// Phase 1 のトレーニング中画面。表形式の入力・休憩タイマー・並べ替えは Phase 2〜3（設計書 3.3 / 5 章）。
struct ActiveWorkoutView: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingExercise = false
    @State private var isConfirmingFinish = false
    @FocusState private var focusedField: NumberField.Field?

    var body: some View {
        NavigationStack {
            List {
                if let workout = viewModel.workout {
                    elapsedSection(workout)
                    ForEach(workout.exercises) { exercise in
                        exerciseSection(exercise, isActive: exercise.id == workout.activeExerciseID)
                    }
                }
                Section {
                    Button("Add Exercise", systemImage: "plus") { isAddingExercise = true }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.liftraBackground)
            .navigationTitle(viewModel.workout?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) { logPanel }
            .sheet(isPresented: $isAddingExercise) {
                AddExerciseSheet(viewModel: viewModel)
            }
            .alert("Finish this workout?", isPresented: $isConfirmingFinish) {
                Button("Finish") { Task { await viewModel.finish() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(viewModel.workout?.completedSetCount ?? 0) sets logged.")
            }
            .errorAlert($viewModel.errorMessage)
        }
        .task { await viewModel.load() }
        .onChange(of: viewModel.isFinished) { _, finished in
            if finished { dismiss() }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Close", systemImage: "chevron.down") { dismiss() }
        }
        // 数字キーボードには閉じるキーが無いため、キーボードの上に「完了」を出す。
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focusedField = nil }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Undo Last Set", systemImage: "arrow.uturn.backward") {
                Task { await viewModel.undoLastSet() }
            }
            .disabled(viewModel.workout?.completedSetCount == 0 || viewModel.isBusy)
            Button("Finish") { isConfirmingFinish = true }
                .fontWeight(.semibold)
                .disabled(viewModel.isBusy)
        }
    }

    private func elapsedSection(_ workout: Workout) -> some View {
        Section {
            Text(workout.startedAt, style: .timer)
                .font(.liftraNumber(.largeTitle, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
    }

    private func exerciseSection(_ exercise: WorkoutExercise, isActive: Bool) -> some View {
        Section {
            ForEach(Array(exercise.completedSets.enumerated()), id: \.element.id) { index, set in
                SetRow(number: index + 1, set: set)
            }
            if exercise.completedSets.isEmpty {
                Text("No sets yet.")
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        } header: {
            Button {
                Task { await viewModel.select(exercise) }
            } label: {
                ExerciseHeader(
                    exercise: exercise,
                    catalogEntry: viewModel.catalogEntry(for: exercise),
                    previous: viewModel.previousRecords[exercise.exerciseID],
                    isActive: isActive
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let active = viewModel.activeExercise {
                Text(active.exerciseName)
                    .font(.headline)
                // 文字を大きくする設定では横に並ばないため、縦に切り替える。
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.m) { numberFields }
                    VStack(spacing: Spacing.s) { numberFields }
                }
                Button("Complete Set", systemImage: "checkmark") {
                    Task { await viewModel.completeSet() }
                }
                .buttonStyle(.liftraPrimary)
                .disabled(viewModel.isBusy)
            } else {
                Text("Add an exercise to start logging.")
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .liftraCard()
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
        .background(Color.liftraBackground.opacity(0.95))
    }

    @ViewBuilder
    private var numberFields: some View {
        NumberField(title: "Weight (kg)", text: $viewModel.weightText, keyboard: .decimalPad, field: .weight, focus: $focusedField)
        NumberField(title: "Reps", text: $viewModel.repsText, keyboard: .numberPad, field: .reps, focus: $focusedField)
    }
}

private struct ExerciseHeader: View {
    let exercise: WorkoutExercise
    let catalogEntry: Exercise?
    let previous: PreviousRecord?
    let isActive: Bool

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                // List の見出しは文字色を薄くするため、相対指定の .primary では灰色のままになる。
                Text(exercise.exerciseName)
                    .font(.title3.bold())
                    .foregroundStyle(Color.primary)
                    .textCase(nil)
                if let catalogEntry {
                    Text("\(Text(catalogEntry.muscleGroup.displayName)) · \(Text(catalogEntry.equipment.displayName))")
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                        .textCase(nil)
                }
                if let previous {
                    Text("Previous: \(previous.sets.compactMap(Self.shortText).joined(separator: ", "))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                        .textCase(nil)
                }
            }
            Spacer()
            if isActive {
                Image(systemName: "circle.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(Text("Current exercise"))
            }
        }
        .contentShape(Rectangle())
        .padding(.top, Spacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(Text("Makes this the exercise you're logging."))
    }

    private static func shortText(_ set: WorkoutSet) -> String? {
        guard let weight = set.weightKg, let reps = set.reps else { return nil }
        return "\(SetMessages.weightText(weight)) × \(reps)"
    }
}

private struct SetRow: View {
    let number: Int
    let set: WorkoutSet

    var body: some View {
        HStack(spacing: Spacing.m) {
            Text("\(number)")
                .font(.liftraNumber(.body))
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(minWidth: 24, alignment: .leading)
            Text(SetMessages.summary(set))
                .font(.liftraNumber(.body))
            Spacer()
            if set.source == .siri {
                Image(systemName: "waveform")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .accessibilityLabel(Text("Logged with Siri"))
            }
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NumberField: View {
    enum Field: Hashable {
        case weight
        case reps
    }

    let title: LocalizedStringResource
    @Binding var text: String
    let keyboard: UIKeyboardType
    let field: Field
    var focus: FocusState<Field?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            TextField(String(localized: title), text: $text)
                .keyboardType(keyboard)
                .focused(focus, equals: field)
                .font(.liftraNumber(.title2, weight: .bold))
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: Layout.minTapTarget)
                .background(Color.liftraBackground, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        }
    }
}

private struct AddExerciseSheet: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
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
                                .foregroundStyle(.primary)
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

import SwiftUI

/// 分割法の1日分（名前・対象部位・種目と予定のセット数）を編集する。
struct RoutineEditorView: View {
    @Bindable var viewModel: RoutineEditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isAddingExercise = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Chest Day", text: $viewModel.draft.name)
                }
                Section {
                    MuscleChips(selected: viewModel.draft.targetMuscles) { viewModel.toggle($0) }
                        .listRowInsets(EdgeInsets(top: Spacing.m, leading: Spacing.l, bottom: Spacing.m, trailing: Spacing.l))
                } header: {
                    Text("Target Muscles")
                } footer: {
                    Text("Adding an exercise selects its main muscle here. The exercise list shows only these muscles unless you turn on Show all exercises.")
                }
                Section {
                    ForEach($viewModel.draft.exercises) { $planned in
                        PlannedExerciseRow(planned: $planned, exercise: viewModel.exercise(for: planned), viewModel: viewModel)
                    }
                    .onDelete { viewModel.removeExercises(at: $0) }
                    .onMove { viewModel.moveExercises(from: $0, to: $1) }
                    Button("Add Exercise", systemImage: "plus") { isAddingExercise = true }
                } header: {
                    // onMove は編集モードの間だけ効くため、並べ替えの入口を見出しに置く。
                    HStack {
                        Text("Exercises")
                        Spacer()
                        if viewModel.draft.exercises.count > 1 {
                            EditButton()
                                .textCase(nil)
                        }
                    }
                }
                Section {
                    Button("Copy Menu for AI", systemImage: "doc.on.doc") {
                        Task { await viewModel.copyMenu() }
                    }
                    .disabled(viewModel.draft.exercises.isEmpty || viewModel.catalog.isEmpty)
                }
            }
            .navigationTitle(viewModel.draft.name.isEmpty ? Text("New Menu") : Text(viewModel.draft.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await viewModel.save() } }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $isAddingExercise) {
                RoutineExercisePicker(viewModel: viewModel)
            }
            .onChange(of: viewModel.isSaved) { _, saved in
                if saved { dismiss() }
            }
            .errorAlert($viewModel.errorMessage)
            .toast($viewModel.toast)
            .restoredExerciseAlert($viewModel.restoredNotice, isSuspended: isAddingExercise)
        }
    }
}

/// 押すと、セット数・目標回数・休憩時間を決める画面に進む（Issue #80）。
private struct PlannedExerciseRow: View {
    @Binding var planned: RoutineExercise
    let exercise: Exercise?
    let viewModel: RoutineEditorViewModel

    var body: some View {
        NavigationLink {
            PlannedExerciseDetail(planned: $planned, name: name, defaultRestSeconds: exercise?.defaultRestSeconds)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(PlannedExerciseFormat.summary(planned))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
    }

    private var name: String {
        exercise.map(viewModel.displayName(of:)) ?? ""
    }
}

private struct PlannedExerciseDetail: View {
    @Binding var planned: RoutineExercise
    let name: String
    let defaultRestSeconds: Int?

    var body: some View {
        Form {
            Section {
                Stepper(value: $planned.setCount, in: Routine.setCountRange) {
                    LabeledContent("Sets") { Text("\(planned.setCount)").monospacedDigit() }
                }
                Picker("Target Reps", selection: $planned.targetReps) {
                    Text("Not set").tag(Int?.none)
                    ForEach(Self.repChoices(including: planned.targetReps), id: \.self) { reps in
                        Text("\(reps) reps").tag(Int?.some(reps))
                    }
                }
            } footer: {
                Text("Liftra suggests a heavier weight once you hit the target reps on every set.")
            }
            Section {
                Picker("Rest", selection: $planned.restSeconds) {
                    Text("Exercise default (\(PlannedExerciseFormat.rest(defaultRestSeconds ?? Workout.defaultRestSeconds)))")
                        .tag(Int?.none)
                    ForEach(Self.restChoices(including: planned.restSeconds), id: \.self) { seconds in
                        Text(PlannedExerciseFormat.rest(seconds)).tag(Int?.some(seconds))
                    }
                }
            } footer: {
                Text("Used by the rest timer after each set of this exercise.")
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 選択肢に無い値（ひな形や以前の値）も、今の値として選べる形で残す。
    private static func repChoices(including current: Int?) -> [Int] {
        Array(Set(Array(1...30) + [40, 50] + [current].compactMap { $0 })).sorted()
    }

    private static func restChoices(including current: Int?) -> [Int] {
        Array(Set(RestTimer.presetSeconds + [current].compactMap { $0 })).sorted()
    }
}

enum PlannedExerciseFormat {
    static func summary(_ planned: RoutineExercise) -> String {
        var parts = [String(localized: "\(planned.setCount) sets")]
        if let reps = planned.targetReps {
            parts.append(String(localized: "\(reps) reps"))
        }
        if let seconds = planned.restSeconds {
            parts.append(String(localized: "Rest \(rest(seconds))"))
        }
        return parts.joined(separator: " · ")
    }

    static func rest(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

/// 部位を複数選べるチップ。押すたびに選択が切り替わる。
struct MuscleChips: View {
    let selected: [MuscleGroup]
    let onToggle: (MuscleGroup) -> Void

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: Spacing.s)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.s) {
            ForEach(MuscleGroup.allCases.filter { $0 != .other }, id: \.self) { muscle in
                let isOn = selected.contains(muscle)
                Button { onToggle(muscle) } label: {
                    Text(muscle.displayName)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget - 8)
                        .foregroundStyle(isOn ? Color.liftraOnPrimary : Color.primary)
                        .background(
                            isOn ? Color.liftraInk : Color.liftraBackground,
                            in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct RoutineExercisePicker: View {
    @Bindable var viewModel: RoutineEditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isCreating = false
    @State private var errorMessage: LocalizedStringResource?
    @State private var detail: Exercise?

    var body: some View {
        let content = viewModel.pickerContent
        NavigationStack {
            List {
                if !viewModel.draft.targetMuscles.isEmpty {
                    Toggle("Show all exercises", isOn: $viewModel.showsAllExercises)
                }
                if !content.options.isEmpty {
                    ExerciseFilterChips(
                        options: content.options,
                        selection: Binding(get: { content.activeFilter }, set: { viewModel.exerciseFilter = $0 })
                    )
                }
                if viewModel.canCreateFromSearch {
                    Button {
                        Task {
                            isCreating = true
                            errorMessage = await viewModel.createFromSearchAndAdd()
                            isCreating = false
                            if errorMessage == nil { dismiss() }
                        }
                    } label: {
                        Label("Create “\(viewModel.searchText)”", systemImage: "plus.circle.fill")
                    }
                    .disabled(isCreating)
                }
                ForEach(content.exercises) { exercise in
                    HStack {
                        Button {
                            viewModel.add(exercise)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(viewModel.displayName(of: exercise)).foregroundStyle(Color.primary)
                                ExerciseCaption(exercise: exercise)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        // 行の中に押せる所が2つあるため、List の行全体のタップにしない。
                        .buttonStyle(.borderless)
                        Button { detail = exercise } label: {
                            Image(systemName: "info.circle")
                                .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Muscles worked by \(viewModel.displayName(of: exercise))"))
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
            .errorAlert($errorMessage)
            .sheet(item: $detail) { exercise in
                ExerciseDetailView(exercise: exercise, name: viewModel.displayName(of: exercise))
            }
        }
    }
}

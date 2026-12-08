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
                    Text("When you add exercises, Liftra shows ones for these muscles first.")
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
            .restoredExerciseAlert($viewModel.restoredNotice, isSuspended: isAddingExercise)
        }
    }
}

private struct PlannedExerciseRow: View {
    @Binding var planned: RoutineExercise
    let exercise: Exercise?
    let viewModel: RoutineEditorViewModel

    var body: some View {
        Stepper(value: $planned.setCount, in: Routine.setCountRange) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.map(viewModel.displayName(of:)) ?? "")
                Text("\(planned.setCount) sets")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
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
        NavigationStack {
            List {
                if !viewModel.draft.targetMuscles.isEmpty {
                    Toggle("Show all exercises", isOn: $viewModel.showsAllExercises)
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
                ForEach(viewModel.candidates) { exercise in
                    HStack {
                        Button {
                            viewModel.add(exercise)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(viewModel.displayName(of: exercise)).foregroundStyle(Color.primary)
                                Text("\(Text(exercise.primaryMuscle?.displayName ?? exercise.muscleGroup.displayName)) · \(Text(exercise.equipment.displayName))")
                                    .font(.footnote)
                                    .foregroundStyle(Color.liftraSecondaryText)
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

import SwiftUI

/// メニュータブから開く種目の一覧。ここで自作種目を作れる（Issue #32）。
struct ExerciseLibraryView: View {
    @Bindable var viewModel: ExerciseLibraryViewModel
    @State private var isCreating = false

    var body: some View {
        List {
            ForEach(viewModel.sections) { section in
                Section {
                    ForEach(section.exercises) { exercise in
                        ExerciseLibraryRow(name: viewModel.displayName(of: exercise), exercise: exercise)
                    }
                } header: {
                    Text(section.group.displayName)
                }
            }
        }
        .overlay {
            if viewModel.sections.isEmpty, !viewModel.searchText.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            }
        }
        .searchable(text: $viewModel.searchText, prompt: Text("Search exercises"))
        .navigationTitle("Exercises")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Exercise", systemImage: "plus") { isCreating = true }
            }
        }
        .sheet(isPresented: $isCreating) {
            NewExerciseForm(initialName: viewModel.searchText) { name, group in
                await viewModel.create(name: name, muscleGroup: group)
            }
        }
        .errorAlert($viewModel.errorMessage)
        .task { await viewModel.load() }
    }
}

private struct ExerciseLibraryRow: View {
    let name: String
    let exercise: Exercise

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(exercise.equipment.displayName)
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            Spacer()
            if exercise.isCustom {
                Text("Custom")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 名前と部位だけを聞く。部位があれば筋肉マップに数えられる。
struct NewExerciseForm: View {
    /// 失敗の理由を返す。nil なら保存できたので閉じる。
    let onSave: (String, MuscleGroup) async -> LocalizedStringResource?
    @State private var name: String
    @State private var muscleGroup: MuscleGroup
    @State private var isSaving = false
    @State private var errorMessage: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    init(
        initialName: String = "",
        muscleGroup: MuscleGroup = .other,
        onSave: @escaping (String, MuscleGroup) async -> LocalizedStringResource?
    ) {
        self.onSave = onSave
        _name = State(initialValue: initialName)
        _muscleGroup = State(initialValue: muscleGroup)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Cable Fly", text: $name)
                        .submitLabel(.done)
                }
                Section {
                    Picker("Muscle", selection: $muscleGroup) {
                        ForEach(MuscleGroup.allCases, id: \.self) { group in
                            Text(group.displayName).tag(group)
                        }
                    }
                } footer: {
                    Text("Pick the main muscle so this exercise counts on the muscle map.")
                }
            }
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            isSaving = true
                            errorMessage = await onSave(trimmedName, muscleGroup)
                            isSaving = false
                            if errorMessage == nil { dismiss() }
                        }
                    }
                    .disabled(trimmedName.isEmpty || isSaving)
                }
            }
            .errorAlert($errorMessage)
        }
    }
}

import SwiftUI

/// メニュータブの「種目」。種目の追加・削除と、鍛える部位の確認をここで行う（Issue #32, #37, #38）。
/// メニュータブの NavigationStack の中に置くので、題名は付けない。
struct ExerciseLibraryView: View {
    @Bindable var viewModel: ExerciseLibraryViewModel
    @State private var isCreating = false
    @State private var detail: Exercise?
    @State private var isShowingHidden = false
    @State private var pendingDeletion: Exercise?
    @State private var selectedGroup: MuscleGroup?

    var body: some View {
        let sections = viewModel.sections
        let group = sections.first { $0.group == selectedGroup }?.group
        List {
            Section {
                Button("New Exercise", systemImage: "plus.circle.fill") { isCreating = true }
                    .font(.headline)
                    .frame(minHeight: Layout.minTapTarget)
                    .listRowBackground(Color.liftraSurface)
                if sections.count > 1 {
                    groupFilter(sections: sections, selected: group)
                        .listRowBackground(Color.liftraSurface)
                }
            }
            ForEach(sections.filter { group == nil || $0.group == group }) { section in
                Section {
                    ForEach(section.exercises) { exercise in
                        Button { detail = exercise } label: {
                            ExerciseLibraryRow(name: viewModel.displayName(of: exercise), exercise: exercise)
                        }
                        .foregroundStyle(Color.primary)
                        .listRowBackground(Color.liftraSurface)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            archiveButton(for: exercise)
                        }
                    }
                } header: {
                    HStack {
                        SectionLabel(title: section.group.displayName)
                        Spacer()
                        Text(verbatim: "\(section.exercises.count)")
                            .font(.liftraNumber(.subheadline, weight: .bold))
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                }
            }
            if !viewModel.hiddenBuiltIns.isEmpty, viewModel.searchText.isEmpty {
                Section {
                    DisclosureGroup("Hidden Exercises (\(viewModel.hiddenBuiltIns.count))", isExpanded: $isShowingHidden) {
                        ForEach(viewModel.hiddenBuiltIns) { exercise in
                            HStack {
                                Text(viewModel.displayName(of: exercise))
                                    .foregroundStyle(Color.liftraSecondaryText)
                                Spacer()
                                Button { Task { await viewModel.restore(exercise) } } label: {
                                    Text("Show")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(Text("Show \(viewModel.displayName(of: exercise))"))
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.liftraBackground)
        .onChange(of: viewModel.searchText) { selectedGroup = nil }
        .onChange(of: sections.map(\.group)) { _, groups in
            if let selectedGroup, !groups.contains(selectedGroup) { self.selectedGroup = nil }
        }
        .overlay {
            if sections.isEmpty, !viewModel.searchText.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            }
        }
        .searchable(text: $viewModel.searchText, prompt: Text("Search exercises"))
        .sheet(isPresented: $isCreating) {
            NewExerciseForm(initialName: viewModel.searchText) { name, equipment, targets in
                await viewModel.create(name: name, equipment: equipment, targets: targets)
            }
        }
        .sheet(item: $detail) { exercise in
            ExerciseDetailView(
                exercise: exercise,
                name: viewModel.displayName(of: exercise),
                onArchive: { Task { await viewModel.archive(exercise) } },
                onSaveNote: { text in Task { await viewModel.saveNote(text, for: exercise) } },
                onSaveMuscles: { targets in await viewModel.saveMuscles(targets, for: exercise) }
            )
        }
        .confirmationDialog(
            "Delete this exercise?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { exercise in
            Button("Delete", role: .destructive) { Task { await viewModel.archive(exercise) } }
        } message: { _ in
            Text("Past workouts keep this exercise.")
        }
        .errorAlert($viewModel.errorMessage)
        .restoredExerciseAlert($viewModel.restoredNotice, isSuspended: isCreating)
        .task { await viewModel.load() }
    }

    private func groupFilter(sections: [ExerciseSection], selected: MuscleGroup?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiftraGlassContainer(spacing: Spacing.s) {
                HStack(spacing: Spacing.s) {
                    filterButton("All", group: nil, selected: selected == nil)
                    ForEach(sections) { section in
                        filterButton(section.group.displayName, group: section.group, selected: selected == section.group)
                    }
                }
                // ガラスの縁の光が ScrollView に切られないよう、上下に余白を残す。
                .padding(.vertical, Spacing.xs)
            }
        }
    }

    private func filterButton(_ title: LocalizedStringResource, group: MuscleGroup?, selected: Bool) -> some View {
        Button {
            selectedGroup = selected ? nil : group
        } label: {
            HStack(spacing: Spacing.xs) {
                if selected {
                    Image(systemName: "checkmark").font(.caption.bold())
                }
                Text(title).font(.subheadline.bold())
            }
            .foregroundStyle(selected ? Color.liftraOnVoice : Color.liftraInk)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .liftraGlass(tint: selected ? Color.liftraVoice : nil, isInteractive: true)
            .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 自作の種目は戻す画面が無いので確認を挟む。標準の種目は「非表示の種目」から戻せるので確認しない。
    @ViewBuilder
    private func archiveButton(for exercise: Exercise) -> some View {
        if exercise.isCustom {
            Button("Delete", systemImage: "trash", role: .destructive) { pendingDeletion = exercise }
        } else {
            Button("Hide", systemImage: "eye.slash") { Task { await viewModel.archive(exercise) } }
                .tint(Color.liftraSecondaryText)
        }
    }
}

private struct ExerciseLibraryRow: View {
    let name: String
    let exercise: Exercise
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.m) {
            if !dynamicTypeSize.isAccessibilitySize {
                ExerciseMuscleFigure(targets: exercise.muscleTargets)
                    .frame(width: 62, height: 56)
                    .padding(Spacing.xs)
                    .background(Color.liftraSurfaceSunken, in: .rect(cornerRadius: Radius.control))
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(name).font(.headline)
                ExerciseCaption(exercise: exercise)
                if exercise.isCustom {
                    Text("Custom")
                        .font(.caption.bold())
                        .foregroundStyle(Color.liftraVoiceText)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.liftraTertiary)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 種目で鍛える部位を図で見せる。メニューに入れる前に、どこに効くかを確かめられるようにする。
struct ExerciseDetailView: View {
    let exercise: Exercise
    let name: String
    /// nil なら一覧から外すボタンを出さない（メニュー編集から開いたとき）。
    var onArchive: (() -> Void)?
    /// 閉じるときに、変えたメモを渡す。
    var onSaveNote: ((String) -> Void)?
    /// nil なら部位を編集するボタンを出さない。失敗の理由を返す（Issue #74）。
    var onSaveMuscles: (([MuscleTarget]) async -> LocalizedStringResource?)?
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingArchive = false
    @State private var isEditingMuscles = false
    @State private var savedTargets: [MuscleTarget]?
    @State private var noteText = ""
    @FocusState private var isEditingNote: Bool

    private var targets: [MuscleTarget] {
        savedTargets ?? exercise.muscleTargets
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    ExerciseMuscleFigure(targets: targets)
                        .frame(maxHeight: 280)
                        .liftraCard()
                    ExerciseMuscleLegend(targets: targets)
                    if !targets.isEmpty {
                        Text(TermExplanations.muscleEmphasis)
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if onSaveMuscles != nil {
                        Button("Edit Muscles", systemImage: "slider.horizontal.3") { isEditingMuscles = true }
                            .frame(minHeight: Layout.minTapTarget)
                    }
                    LabeledContent("Equipment") { Text(exercise.equipment.displayName) }
                    if onSaveNote != nil {
                        noteField
                    } else if let note = exercise.note {
                        LabeledContent("Note") { Text(note) }
                    }
                    if let onArchive {
                        Button(role: exercise.isCustom ? .destructive : nil) {
                            isConfirmingArchive = true
                        } label: {
                            Text(exercise.isCustom ? "Delete Exercise" : "Hide Exercise")
                                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .confirmationDialog(
                            exercise.isCustom ? "Delete this exercise?" : "Hide this exercise?",
                            isPresented: $isConfirmingArchive,
                            titleVisibility: .visible
                        ) {
                            Button(exercise.isCustom ? "Delete" : "Hide", role: .destructive) {
                                onArchive()
                                dismiss()
                            }
                        } message: {
                            Text("Past workouts keep this exercise.")
                        }
                    }
                }
                .padding()
            }
            .background(Color.liftraBackground)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                // 複数行の欄では Return が改行になり、キーボードを閉じる手段が無いため。
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide Keyboard") { isEditingNote = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $isEditingMuscles) {
            MuscleTargetEditor(name: name, initialTargets: targets) { edited in
                let failure = await onSaveMuscles?(edited)
                if failure == nil { savedTargets = MuscleTarget.normalized(edited) }
                return failure
            }
        }
        .onAppear { noteText = exercise.note ?? "" }
        // 「完了」だけでなく下へ払って閉じたときも残すため、閉じた時点で渡す。
        .onDisappear {
            if noteText != (exercise.note ?? "") { onSaveNote?(noteText) }
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Note")
                .font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)
            TextField("Seat height, grip width…", text: $noteText, axis: .vertical)
                .lineLimit(2...5)
                .focused($isEditingNote)
                .padding(Spacing.m)
                .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { isEditingNote = true }
                .accessibilityLabel(Text("Note"))
                .onChange(of: noteText) { _, newValue in
                    guard newValue.count > Exercise.maxNoteLength else { return }
                    noteText = String(newValue.prefix(Exercise.maxNoteLength))
                    AccessibilityNotification.Announcement(String(localized: "The note is at its limit.")).post()
                }
            HStack(alignment: .firstTextBaseline) {
                Text("Saved when you close this screen.")
                Spacer()
                if remainingNoteCharacters <= Self.remainingCountThreshold {
                    Text("\(remainingNoteCharacters) left")
                        .monospacedDigit()
                }
            }
            .font(.footnote)
            .foregroundStyle(Color.liftraSecondaryText)
        }
    }

    private static let remainingCountThreshold = 20

    private var remainingNoteCharacters: Int {
        max(Exercise.maxNoteLength - noteText.count, 0)
    }
}

/// 名前・器具・鍛える筋肉を聞く。筋肉を選べば効き具合に応じて筋肉マップに数えられる。
struct NewExerciseForm: View {
    /// 失敗の理由を返す。nil なら保存できたので閉じる。
    let onSave: (String, Equipment, [MuscleTarget]) async -> LocalizedStringResource?
    @State private var name: String
    @State private var equipment: Equipment = .other
    @State private var targets: [MuscleTarget] = []
    @State private var isSaving = false
    @State private var errorMessage: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    init(
        initialName: String = "",
        onSave: @escaping (String, Equipment, [MuscleTarget]) async -> LocalizedStringResource?
    ) {
        self.onSave = onSave
        _name = State(initialValue: initialName)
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
                    Picker("Equipment", selection: $equipment) {
                        ForEach(Equipment.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                }
                MuscleTargetSections(targets: $targets)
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
                            errorMessage = await onSave(trimmedName, equipment, targets)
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

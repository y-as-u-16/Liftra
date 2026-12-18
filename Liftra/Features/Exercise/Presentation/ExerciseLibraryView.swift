import SwiftUI

/// メニュータブの「種目」。種目の追加・削除と、鍛える部位の確認をここで行う（Issue #32, #37, #38）。
/// メニュータブの NavigationStack の中に置くので、題名は付けない。
struct ExerciseLibraryView: View {
    @Bindable var viewModel: ExerciseLibraryViewModel
    @State private var isCreating = false
    @State private var detail: Exercise?
    @State private var isShowingHidden = false
    @State private var pendingDeletion: Exercise?
    @State private var selectedFilter: ExerciseLibraryFilter?

    var body: some View {
        let sections = viewModel.sections
        let options = ExerciseLibraryFilter.options(for: sections)
        let filter = selectedFilter.flatMap { options.contains($0) ? $0 : nil }
        List {
            Section {
                Button("New Exercise", systemImage: "plus.circle.fill") { isCreating = true }
                    .font(.headline)
                    .frame(minHeight: Layout.minTapTarget)
                    .listRowBackground(Color.liftraSurface)
                if sections.count > 1 {
                    groupFilter(options: options, selected: filter)
                        .listRowBackground(Color.liftraSurface)
                }
            }
            ForEach(sections.filter { filter?.includes($0) ?? true }) { section in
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
        .onChange(of: viewModel.searchText) { selectedFilter = nil }
        .onChange(of: options) { _, options in
            if let selectedFilter, !options.contains(selectedFilter) { self.selectedFilter = nil }
        }
        .overlay {
            if sections.isEmpty, !viewModel.searchText.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            }
        }
        .searchable(text: $viewModel.searchText, prompt: Text("Search exercises"))
        .sheet(isPresented: $isCreating) {
            NewExerciseForm(initialName: viewModel.searchText) { draft in
                await viewModel.create(
                    name: draft.name, equipment: draft.equipment, trackingType: draft.trackingType, targets: draft.targets
                )
            }
        }
        .sheet(item: $detail) { exercise in
            ExerciseDetailView(
                exercise: exercise,
                name: viewModel.displayName(of: exercise),
                onArchive: { Task { await viewModel.archive(exercise) } },
                onSaveNote: { text in Task { await viewModel.saveNote(text, for: exercise) } },
                onSaveMuscles: { targets in await viewModel.saveMuscles(targets, for: exercise) },
                onSaveTrackingType: { type in await viewModel.saveTrackingType(type, for: exercise) }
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

    private func groupFilter(options: [ExerciseLibraryFilter], selected: ExerciseLibraryFilter?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                filterButton("All", filter: nil, selected: selected == nil)
                ForEach(options, id: \.self) { option in
                    filterButton(option.displayName, filter: option, selected: selected == option)
                }
            }
        }
    }

    private func filterButton(_ title: LocalizedStringResource, filter: ExerciseLibraryFilter?, selected: Bool) -> some View {
        Button {
            selectedFilter = selected ? nil : filter
        } label: {
            HStack(spacing: Spacing.xs) {
                if selected {
                    Image(systemName: "checkmark").font(.caption.bold())
                }
                Text(title).font(.subheadline.bold())
            }
            // 選択中は分析の指標チップと同じ黒。朱の面は主ボタンに取っておく（ui-spec 1章）。
            .foregroundStyle(selected ? Color.liftraOnPrimary : Color.liftraInk)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(selected ? Color.liftraInk : Color.liftraSurfaceSunken, in: Capsule())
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
    /// nil なら記録方式を切り替えず、表示だけにする。失敗の理由を返す（Issue #111）。
    var onSaveTrackingType: ((TrackingType) async -> TrackingTypeSaveOutcome)?
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingArchive = false
    @State private var isEditingMuscles = false
    @State private var savedTargets: [MuscleTarget]?
    @State private var savedTrackingType: TrackingType?
    @State private var isSavingTrackingType = false
    @State private var errorMessage: LocalizedStringResource?
    @State private var noteText = ""
    @FocusState private var isEditingNote: Bool

    private var targets: [MuscleTarget] {
        savedTargets ?? exercise.muscleTargets
    }

    private var trackingType: TrackingType {
        savedTrackingType ?? exercise.trackingType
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
                    if trackingType.isSwitchable {
                        trackingField
                    }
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
        .errorAlert($errorMessage)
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

    private var trackingField: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if onSaveTrackingType != nil {
                LabeledContent("Tracking") {
                    Picker("Tracking", selection: Binding(get: { trackingType }, set: { saveTrackingType($0) })) {
                        ForEach(TrackingType.switchable, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .labelsHidden()
                    // 続けて切り替えると保存の順が入れ替わり、失敗時に戻す値もずれるため、保存中は止める。
                    .disabled(isSavingTrackingType)
                }
                Text(TrackingType.switchingHint)
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LabeledContent("Tracking") { Text(trackingType.displayName) }
            }
        }
    }

    /// 選んだ値をすぐ映し、保存されなかったら元に戻す。失敗したときだけ理由を出す。
    private func saveTrackingType(_ newValue: TrackingType) {
        let previous = trackingType
        guard newValue != previous, !isSavingTrackingType, let onSaveTrackingType else { return }
        savedTrackingType = newValue
        isSavingTrackingType = true
        Task {
            let outcome = await onSaveTrackingType(newValue)
            isSavingTrackingType = false
            switch outcome {
            case .saved:
                break
            case .unchanged:
                savedTrackingType = previous
            case .failed(let message):
                savedTrackingType = previous
                errorMessage = message
            }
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

struct NewExerciseDraft {
    let name: String
    let equipment: Equipment
    let trackingType: TrackingType
    let targets: [MuscleTarget]
}

/// 名前・器具・記録方式・鍛える筋肉を聞く。筋肉を選べば効き具合に応じて筋肉マップに数えられる。
struct NewExerciseForm: View {
    /// 失敗の理由を返す。nil なら保存できたので閉じる。
    let onSave: (NewExerciseDraft) async -> LocalizedStringResource?
    @State private var name: String
    @State private var equipment: Equipment = .other
    @State private var trackingType: TrackingType = .weightAndReps
    @State private var targets: [MuscleTarget] = []
    @State private var isSaving = false
    @State private var errorMessage: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    init(
        initialName: String = "",
        onSave: @escaping (NewExerciseDraft) async -> LocalizedStringResource?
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
                Section {
                    Picker("Tracking", selection: $trackingType) {
                        ForEach(TrackingType.switchable, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                } footer: {
                    Text(TrackingType.switchingHint)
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
                            errorMessage = await onSave(NewExerciseDraft(
                                name: trimmedName, equipment: equipment, trackingType: trackingType, targets: targets
                            ))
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

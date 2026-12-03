import SwiftUI

/// メニュータブ（Issue #32）。作る・直すことをここに集め、ホームは始めることに絞る。
/// メニュー（種目の組み合わせ）と、それを回す順番を別々に編集する。
struct SplitView: View {
    @Bindable var viewModel: SplitViewModel
    @State private var editor: RoutineEditorViewModel?
    @State private var pendingTemplate: SplitTemplate?
    @State private var isShowingLibrary = false

    var body: some View {
        NavigationStack {
            List {
                if viewModel.routines.isEmpty {
                    templatesSection(header: "Start from a template")
                } else {
                    rotationSection
                }
                menusSection
                exercisesSection
                if !viewModel.routines.isEmpty {
                    templatesSection(header: "Replace with a template")
                }
            }
            .navigationTitle("Menu")
            .toolbar {
                if !viewModel.routines.isEmpty {
                    ToolbarItem(placement: .primaryAction) { EditButton() }
                }
            }
            .navigationDestination(isPresented: $isShowingLibrary) {
                ExerciseLibraryView(viewModel: viewModel.library)
            }
            // 一覧で作った種目を、すぐ後に開くメニュー編集の候補に出すため。
            .onChange(of: isShowingLibrary) { _, isShowing in
                if !isShowing { Task { await viewModel.load() } }
            }
            .sheet(item: $editor, onDismiss: { Task { await viewModel.load() } }) { editor in
                RoutineEditorView(viewModel: editor)
            }
            .alert(
                "Replace your split?",
                isPresented: Binding(get: { pendingTemplate != nil }, set: { if !$0 { pendingTemplate = nil } }),
                presenting: pendingTemplate
            ) { template in
                Button("Replace", role: .destructive) { Task { await viewModel.apply(template) } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Your current days will be replaced. Past workouts are kept.")
            }
            .errorAlert($viewModel.errorMessage)
        }
        .task { await viewModel.load() }
    }

    private var rotationSection: some View {
        let slots = Array(viewModel.slots.enumerated())
        return Section {
            ForEach(slots, id: \.element.id) { index, slot in
                Button { editor = viewModel.makeEditor(for: slot.routine) } label: {
                    RotationRow(index: index, routine: slot.routine, isNext: index == viewModel.split.nextIndex)
                }
                .foregroundStyle(Color.primary)
                .accessibilityHint(Text("Edits the exercises in this menu."))
                .deleteDisabled(slots.count <= 1)
            }
            .onDelete { offsets in Task { await viewModel.removeFromRotation(at: offsets) } }
            .onMove { source, destination in Task { await viewModel.moveRotation(from: source, to: destination) } }
            Menu {
                ForEach(viewModel.routines) { routine in
                    Button(routine.name) { Task { await viewModel.addToRotation(routine) } }
                }
            } label: {
                Label("Add to Rotation", systemImage: "plus")
            }
            .disabled(viewModel.isSavingRotation)
        } header: {
            Text("Rotation")
        } footer: {
            Text("Days repeat in this order. The same menu can appear more than once, like Upper A → Lower → Upper B → Lower.")
        }
    }

    private var menusSection: some View {
        Section {
            ForEach(viewModel.routines) { routine in
                Button { editor = viewModel.makeEditor(for: routine) } label: {
                    HStack {
                        RoutineRow(routine: routine)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.liftraTertiary)
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(Color.primary)
                .accessibilityHint(Text("Edits the exercises in this menu."))
            }
            .onDelete { offsets in Task { await viewModel.delete(at: offsets) } }
            .onMove { source, destination in Task { await viewModel.move(from: source, to: destination) } }
            Button("New Menu", systemImage: "plus") { editor = viewModel.makeEditor(for: nil) }
        } header: {
            if !viewModel.routines.isEmpty {
                Text("My Menus")
            }
        } footer: {
            if !viewModel.routines.isEmpty {
                Text("Tap a menu to change its exercises. Deleting a menu also removes it from the rotation.")
            }
        }
    }

    private var exercisesSection: some View {
        Section {
            Button { isShowingLibrary = true } label: {
                HStack {
                    Label("All Exercises", systemImage: "list.bullet")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.liftraTertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .foregroundStyle(Color.primary)
        } header: {
            Text("Exercises")
        } footer: {
            Text("Add your own exercises here. They also appear when you build a menu or log a workout.")
        }
    }

    private func templatesSection(header: LocalizedStringResource) -> some View {
        Section {
            ForEach(SplitTemplate.all) { template in
                Button {
                    if viewModel.routines.isEmpty {
                        Task { await viewModel.apply(template) }
                    } else {
                        pendingTemplate = template
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).foregroundStyle(Color.primary)
                        Text(template.days.map { String(localized: $0.name) }.joined(separator: " → "))
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                }
            }
        } header: {
            Text(header)
        }
    }
}

struct RoutineRow: View {
    let routine: Routine
    var isNext = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name)
                    .font(.body.weight(.semibold))
                Text(MuscleList(routine.targetMuscles).text)
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                Text("\(routine.exercises.count) exercises · \(routine.exercises.reduce(0) { $0 + $1.setCount }) sets")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            Spacer()
            if isNext {
                Text("Next")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.liftraOnPrimary)
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, Spacing.xs)
                    .background(Color.liftraInk, in: Capsule())
                    .fixedSize()
                    .accessibilityLabel(Text("Up next"))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 回す順番の1行。番号・メニュー・「次」を VoiceOver で1つにまとめて読む。
/// 同じメニューが何度も出るので、番号まで読まないと区別できない。
struct RotationRow: View {
    let index: Int
    let routine: Routine
    let isNext: Bool
    @ScaledMetric(relativeTo: .subheadline) private var numberWidth: CGFloat = 20

    var body: some View {
        HStack(spacing: Spacing.m) {
            Text("\(index + 1)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(minWidth: numberWidth)
                .accessibilityLabel(Text("Day \(index + 1)"))
            RoutineRow(routine: routine, isNext: isNext)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.liftraTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 部位名を「胸・肩・上腕三頭筋」のようにつなげる。
struct MuscleList {
    let muscles: [MuscleGroup]

    init(_ muscles: [MuscleGroup]) {
        self.muscles = muscles
    }

    var text: String {
        muscles.map { String(localized: $0.displayName) }.joined(separator: " · ")
    }
}

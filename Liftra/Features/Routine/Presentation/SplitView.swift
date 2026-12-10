import SwiftUI

/// メニュータブ（Issue #32, #39）。作る・直すことをここに集め、ホームは始めることに絞る。
/// 上の切り替えで「メニュー」と「種目」を行き来する。種目の追加の入口を、メニューと同じ高さに置くため。
struct SplitView: View {
    enum Page: Hashable {
        case menus
        case exercises
    }

    @Bindable var viewModel: SplitViewModel
    @State private var page: Page = .menus
    @State private var editor: RoutineEditorViewModel?
    @State private var pendingTemplate: SplitTemplate?

    var body: some View {
        NavigationStack {
            Group {
                switch page {
                case .menus: menusList
                case .exercises: ExerciseLibraryView(viewModel: viewModel.library)
                }
            }
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $page) {
                        Text("Menus").tag(Page.menus)
                        Text("Exercises").tag(Page.exercises)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            // 種目で作った・消した種目を、すぐ後に開くメニュー編集の候補に反映するため。
            .onChange(of: page) { _, page in
                if page == .menus { Task { await viewModel.load() } }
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

    private var menusList: some View {
        List {
            if viewModel.routines.isEmpty {
                templatesSection
            } else {
                rotationToggleSection
                if viewModel.split.isRotationEnabled {
                    rotationSection
                }
            }
            menusSection
        }
        .toolbar {
            if !viewModel.routines.isEmpty {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .primaryAction) { templateMenu }
            }
        }
    }

    private var rotationToggleSection: some View {
        Section {
            Toggle(
                "Rotate Menus",
                isOn: Binding(get: { viewModel.split.isRotationEnabled }, set: { isOn in Task { await viewModel.setRotationEnabled(isOn) } })
            )
        } footer: {
            Text(viewModel.split.isRotationEnabled ? "Home suggests the next menu in this order." : "Pick any menu on Home.")
        }
    }

    private var rotationSection: some View {
        let slots = Array(viewModel.slots.enumerated())
        return Section {
            ForEach(slots, id: \.element.id) { index, slot in
                RotationRow(index: index, routine: slot.routine, isNext: index == viewModel.split.nextIndex)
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
                .font(.body.weight(.semibold))
        } header: {
            if !viewModel.routines.isEmpty {
                Text("My Menus")
            }
        }
    }

    /// めったに使わないので、一覧には並べず右上にしまう。
    private var templateMenu: some View {
        Menu {
            Section("Replace with a template") {
                ForEach(SplitTemplate.all) { template in
                    Button { pendingTemplate = template } label: {
                        Text(template.name)
                        Text(template.recommendation)
                    }
                }
            }
        } label: {
            Label("Templates", systemImage: "square.grid.2x2")
        }
    }

    private var templatesSection: some View {
        Section {
            ForEach(SplitTemplate.all) { template in
                Button {
                    Task { await viewModel.apply(template) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).foregroundStyle(Color.primary)
                        Text(template.recommendation)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.primary)
                        Text(template.days.map { String(localized: $0.name) }.joined(separator: " → "))
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                }
            }
        } header: {
            Text("Start from a template")
        }
    }
}

struct RoutineRow: View {
    let routine: Routine
    var isNext = false
    /// 回す順番の行では名前だけにする。同じメニューが下の一覧にも出るので、詳しい中身はそちらで足りる。
    var showsDetail = true

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.name)
                    .font(.body.weight(.semibold))
                if showsDetail {
                    Text("\(MuscleList(routine.targetMuscles).text) · \(routine.exercises.count) exercises")
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                        .lineLimit(1)
                }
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
            RoutineRow(routine: routine, isNext: isNext, showsDetail: false)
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

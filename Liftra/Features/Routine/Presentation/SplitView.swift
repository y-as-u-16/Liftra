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
                rotationSection
                copySection
            }
            menusSection
            adSection
        }
        .scrollContentBackground(.hidden)
        .toast($viewModel.toast)
        .background(Color.liftraBackground)
        .toolbar {
            if !viewModel.routines.isEmpty {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .primaryAction) { templateMenu }
            }
        }
    }

    private var rotationSection: some View {
        Section {
            Toggle(
                "Rotate Menus",
                isOn: Binding(get: { viewModel.split.isRotationEnabled }, set: { isOn in Task { await viewModel.setRotationEnabled(isOn) } })
            )
            .font(.headline)
            .tint(Color.liftraVoice)
            .listRowBackground(Color.liftraSurface)
            if viewModel.split.isRotationEnabled {
                rotationRows
            }
        } header: {
            SectionLabel(title: "Rotation")
        } footer: {
            Text(viewModel.split.isRotationEnabled ? "Home suggests the next menu in this order. Touch and hold a day to make it next." : "Pick any menu on Home.")
        }
    }

    @ViewBuilder
    private var rotationRows: some View {
        let slots = Array(viewModel.slots.enumerated())
        ForEach(slots, id: \.element.id) { index, slot in
            let isNext = index == viewModel.split.nextIndex
            RotationRow(index: index, routine: slot.routine, isNext: isNext)
                .listRowBackground(isNext ? Color(white: 0.10) : Color.liftraSurface)
                .deleteDisabled(slots.count <= 1)
                .contextMenu {
                    if !isNext {
                        Button("Make Next", systemImage: "arrow.right.circle") {
                            Task { await viewModel.chooseNext(at: index) }
                        }
                    }
                }
                .accessibilityActions {
                    if !isNext {
                        Button("Make Next") { Task { await viewModel.chooseNext(at: index) } }
                    }
                }
        }
        .onDelete { offsets in Task { await viewModel.removeFromRotation(at: offsets) } }
        .onMove { source, destination in Task { await viewModel.moveRotation(from: source, to: destination) } }
        Menu {
            ForEach(viewModel.routines) { routine in
                Button(routine.name) { Task { await viewModel.addToRotation(routine) } }
            }
        } label: {
            Label("Add to Rotation", systemImage: "plus.circle.fill")
                .font(.subheadline.bold())
        }
        .listRowBackground(Color.liftraSurface)
        .disabled(viewModel.isSavingRotation)
    }

    private var copySection: some View {
        Section {
            Button { Task { await viewModel.copySplit() } } label: {
                HStack(spacing: Spacing.m) {
                    Image(systemName: "doc.on.doc")
                        .font(.headline)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Copy Split for AI")
                            .font(.headline)
                        Text("Paste it into ChatGPT, Claude, or any other AI to ask for advice.")
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: Layout.minTapTarget)
                .contentShape(Rectangle())
            }
            .foregroundStyle(Color.liftraInk)
            .listRowBackground(Color.liftraSurface)
            // 種目を読み込めないままコピーすると、種目名の無い文章になる。
            .disabled(viewModel.catalog.isEmpty)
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
                .listRowBackground(Color.liftraSurface)
                .accessibilityHint(Text("Edits the exercises in this menu."))
                .contextMenu {
                    if canCopy(routine) {
                        Button("Copy Menu for AI", systemImage: "doc.on.doc") {
                            Task { await viewModel.copyMenu(routine) }
                        }
                    }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        Task { await viewModel.duplicate(routine) }
                    }
                }
                // 長押しのメニューは VoiceOver では見つけにくいため、操作の一覧にも出す。
                .accessibilityActions {
                    if canCopy(routine) {
                        Button("Copy Menu for AI") { Task { await viewModel.copyMenu(routine) } }
                    }
                    Button("Duplicate") { Task { await viewModel.duplicate(routine) } }
                }
            }
            .onDelete { offsets in Task { await viewModel.delete(at: offsets) } }
            .onMove { source, destination in Task { await viewModel.move(from: source, to: destination) } }
            Button("New Menu", systemImage: "plus.circle.fill") { editor = viewModel.makeEditor(for: nil) }
                .font(.headline)
                .frame(minHeight: Layout.minTapTarget)
                .listRowBackground(Color.liftraSurface)
        } header: {
            if !viewModel.routines.isEmpty {
                SectionLabel(title: "My Menus")
            }
        }
    }

    private func canCopy(_ routine: Routine) -> Bool {
        !routine.exercises.isEmpty && !viewModel.catalog.isEmpty
    }

    /// 編集のボタンと押し間違えないよう、行の間ではなく一覧の最後に置く。
    private var adSection: some View {
        Section {
            BannerAdSection()
                // List は区切りの角を丸く切り抜く。広告の角が欠けないよう、切り抜かれる分を下に空ける。
                .padding(.bottom, Spacing.xxl)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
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
                    HStack(spacing: Spacing.m) {
                        RoutineFigure(groups: template.days.flatMap(\.muscles))
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(template.name).font(.title3.bold())
                            Text(template.recommendation).font(.footnote.weight(.semibold))
                            Text(template.days.map { String(localized: $0.name) }.joined(separator: " → "))
                                .font(.footnote)
                                .foregroundStyle(Color.liftraSecondaryText)
                        }
                        .foregroundStyle(Color.liftraInk)
                        .multilineTextAlignment(.leading)
                    }
                    .padding(.vertical, Spacing.s)
                }
                .listRowBackground(Color.liftraSurface)
            }
        } header: {
            SectionLabel(title: "Start from a template")
        }
    }
}

private struct RoutineFigure: View {
    let groups: [MuscleGroup]

    var body: some View {
        let targets = Muscle.allCases.filter { groups.contains($0.group) }
            .map { MuscleTarget(muscle: $0, emphasis: .high) }
        ExerciseMuscleFigure(targets: targets)
            .frame(width: 76, height: 72)
            .padding(Spacing.xs)
            .background(Color.liftraSurfaceSunken, in: .rect(cornerRadius: Radius.control))
    }
}

struct RoutineRow: View {
    let routine: Routine
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.m) {
            if !dynamicTypeSize.isAccessibilitySize {
                RoutineFigure(groups: routine.targetMuscles)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(routine.name).font(.title3.bold())
                Text("\(MuscleList(routine.targetMuscles).text) · \(routine.exercises.count) exercises")
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(routine.exercises.reduce(0) { $0 + $1.setCount }) sets")
                    .font(.liftraNumber(.footnote, weight: .bold))
            }
            Spacer()
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.xs)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(verbatim: String(format: "%02d", index + 1))
                .font(.title.weight(.black).width(.condensed).italic().monospacedDigit())
                .foregroundStyle(isNext ? Color.liftraVoice : Color.liftraSecondaryText)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(minWidth: 42, minHeight: Layout.minTapTarget)
                .accessibilityLabel(Text("Day \(index + 1)"))
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(spacing: Spacing.s))
            layout {
                Text(routine.name)
                    .font(.headline)
                    .foregroundStyle(isNext ? Color.white : Color.liftraInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isNext {
                    // List の行では Label のアイコンが固定幅の列に置かれ、矢印と文字の間が空きすぎる。
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "arrow.right")
                        Text("Next")
                    }
                    .font(.caption.bold())
                    .foregroundStyle(Color.liftraOnVoice)
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, Spacing.xs)
                    .background(Color.liftraVoice, in: Capsule())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Up next"))
                }
            }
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

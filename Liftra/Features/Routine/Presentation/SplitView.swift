import SwiftUI

/// 自分の分割法（ルーティンの並び）を作る・並べ替える画面。
struct SplitView: View {
    @Bindable var viewModel: SplitViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var editor: RoutineEditorViewModel?
    @State private var pendingTemplate: SplitTemplate?

    var body: some View {
        NavigationStack {
            List {
                if viewModel.routines.isEmpty {
                    templatesSection(header: "Start from a template")
                } else {
                    Section {
                        ForEach(viewModel.routines) { routine in
                            Button { editor = viewModel.makeEditor(for: routine) } label: {
                                RoutineRow(routine: routine)
                            }
                            .foregroundStyle(Color.primary)
                        }
                        .onDelete { offsets in Task { await viewModel.delete(at: offsets) } }
                        .onMove { source, destination in Task { await viewModel.move(from: source, to: destination) } }
                    } footer: {
                        Text("Days repeat in this order. Liftra suggests the day after the one you did last.")
                    }
                }
                Section {
                    Button("Add Day", systemImage: "plus") { editor = viewModel.makeEditor(for: nil) }
                }
                if !viewModel.routines.isEmpty {
                    templatesSection(header: "Replace with a template")
                }
            }
            .navigationTitle("My Split")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                if !viewModel.routines.isEmpty {
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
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
                    .background(Color.accentColor, in: Capsule())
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

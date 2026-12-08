import SwiftUI

/// 筋肉ごとに効き具合を選ぶ Form の欄（Issue #75）。種目の作成と部位の編集で使う。
struct MuscleTargetSections: View {
    @Binding var targets: [MuscleTarget]

    var body: some View {
        Section {
            ExerciseMuscleFigure(targets: targets)
                .frame(height: 160)
                .listRowBackground(Color.clear)
        } footer: {
            Text("On the home map, a set counts as 1 set for Major, 0.6 for Moderate, and 0.3 for Minor.")
        }
        ForEach(MuscleTargetGroup.all) { group in
            Section {
                ForEach(group.muscles, id: \.self) { muscle in
                    Picker(selection: emphasis(of: muscle)) {
                        Text("Not Used").tag(MuscleEmphasis?.none)
                        ForEach(MuscleEmphasis.allCases.reversed(), id: \.self) { emphasis in
                            Text(emphasis.displayName).tag(Optional(emphasis))
                        }
                    } label: {
                        Text(muscle.displayName)
                    }
                    .pickerStyle(.menu)
                }
            } header: {
                Text(group.title)
            }
        }
    }

    private func emphasis(of muscle: Muscle) -> Binding<MuscleEmphasis?> {
        Binding(
            get: { targets.first { $0.muscle == muscle }?.emphasis },
            set: { newValue in
                let others = targets.filter { $0.muscle != muscle }
                let added = newValue.map { [MuscleTarget(muscle: muscle, emphasis: $0)] } ?? []
                targets = MuscleTarget.normalized(others + added)
            }
        )
    }
}

/// 筋肉が1つしかない部位を腕・脚にまとめ、欄が細切れにならないようにする。
struct MuscleTargetGroup: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let muscles: [Muscle]

    static let all: [MuscleTargetGroup] = [
        MuscleTargetGroup(id: "chest", title: MuscleGroup.chest.displayName, muscles: MuscleGroup.chest.muscles),
        MuscleTargetGroup(id: "back", title: MuscleGroup.back.displayName, muscles: MuscleGroup.back.muscles),
        MuscleTargetGroup(id: "shoulders", title: MuscleGroup.shoulders.displayName, muscles: MuscleGroup.shoulders.muscles),
        MuscleTargetGroup(id: "arms", title: "Arms", muscles: [.biceps, .triceps, .forearms]),
        MuscleTargetGroup(id: "core", title: MuscleGroup.core.displayName, muscles: MuscleGroup.core.muscles),
        MuscleTargetGroup(id: "legs", title: "Legs", muscles: [.quadriceps, .hamstrings, .glutes, .adductors, .calves]),
    ]
}

/// 種目の詳細から部位と効き具合を変えるシート（Issue #74）。
struct MuscleTargetEditor: View {
    let name: String
    /// 失敗の理由を返す。nil なら保存できたので閉じる。
    let onSave: ([MuscleTarget]) async -> LocalizedStringResource?
    @State private var targets: [MuscleTarget]
    @State private var isSaving = false
    @State private var errorMessage: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    init(name: String, initialTargets: [MuscleTarget], onSave: @escaping ([MuscleTarget]) async -> LocalizedStringResource?) {
        self.name = name
        self.onSave = onSave
        _targets = State(initialValue: initialTargets)
    }

    var body: some View {
        NavigationStack {
            Form {
                MuscleTargetSections(targets: $targets)
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            isSaving = true
                            errorMessage = await onSave(targets)
                            isSaving = false
                            if errorMessage == nil { dismiss() }
                        }
                    }
                    .disabled(isSaving)
                }
            }
            .errorAlert($errorMessage)
        }
    }
}

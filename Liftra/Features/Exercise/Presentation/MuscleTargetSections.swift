import SwiftUI

/// 筋肉ごとに効き具合を選ぶ Form の欄（Issue #75）。種目の作成と部位の編集で使う。
/// 主な入口は図のタップ。小さい筋肉と VoiceOver のために、部位ごとに畳んだ一覧でも同じ選択ができる。
struct MuscleTargetSections: View {
    @Binding var targets: [MuscleTarget]

    var body: some View {
        Section {
            MuscleTargetPickerFigure(targets: $targets)
                .padding(.vertical, Spacing.s)
            ExerciseMuscleLegend(targets: targets)
        } header: {
            // 図は読み上げから外しているので、図の操作の案内も読ませない。VoiceOver では下の一覧で選ぶ。
            Text("Tap the muscles this exercise works")
                .accessibilityHidden(true)
        } footer: {
            Text("Each tap switches Major → Moderate → Minor → Not Used.")
                .accessibilityHidden(true)
        }
        Section {
            ForEach(MuscleTargetGroup.all) { group in
                DisclosureGroup {
                    ForEach(group.muscles, id: \.self, content: picker)
                } label: {
                    groupLabel(group)
                }
            }
        } header: {
            Text("Choose from a List")
        } footer: {
            Text("On the home map and in Analytics, Major counts as 1 set, Moderate as 0.6, and Minor as 0.3.")
        }
    }

    private func picker(for muscle: Muscle) -> some View {
        Picker(selection: emphasis(of: muscle)) {
            ForEach(MuscleEmphasis.allCases.reversed(), id: \.self) { emphasis in
                Text(emphasis.displayName).tag(Optional(emphasis))
            }
            Text("Not Used").tag(MuscleEmphasis?.none)
        } label: {
            Text(muscle.displayName)
        }
        .pickerStyle(.menu)
    }

    private func groupLabel(_ group: MuscleTargetGroup) -> some View {
        let chosen = targets.filter { group.muscles.contains($0.muscle) }.count
        return HStack {
            Text(group.title)
            Spacer()
            if chosen > 0 {
                Text("\(chosen) chosen")
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func emphasis(of muscle: Muscle) -> Binding<MuscleEmphasis?> {
        Binding(
            get: { targets.first { $0.muscle == muscle }?.emphasis },
            set: { targets = MuscleTarget.setting(muscle, to: $0, in: targets) }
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
    private let initialTargets: [MuscleTarget]
    @State private var targets: [MuscleTarget]
    @State private var isSaving = false
    @State private var errorMessage: LocalizedStringResource?
    @Environment(\.dismiss) private var dismiss

    init(name: String, initialTargets: [MuscleTarget], onSave: @escaping ([MuscleTarget]) async -> LocalizedStringResource?) {
        self.name = name
        self.onSave = onSave
        self.initialTargets = initialTargets
        _targets = State(initialValue: initialTargets)
    }

    var body: some View {
        NavigationStack {
            Form {
                // 集計は保存した部位で過去の記録まで数え直すため、変えたら保存の前に知らせる（Issue #79）。
                if targets != initialTargets {
                    Section {
                        Label("Saving also changes past totals on the home muscle map and in Analytics.", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                }
                MuscleTargetSections(targets: $targets)
            }
            // 警告は画面の上端に出るので、下の部位を操作中の VoiceOver 利用者には読み上げて知らせる。
            .onChange(of: targets != initialTargets) { _, isChanged in
                guard isChanged else { return }
                AccessibilityNotification.Announcement(String(localized: "Saving also changes past totals on the home muscle map and in Analytics.")).post()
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

import SwiftUI

struct WorkoutDetailView: View {
    @State var viewModel: WorkoutDetailViewModel
    let onDeleted: () -> Void
    let onResumed: () -> Void

    @State private var isConfirmingDelete = false
    @State private var share: WorkoutShareViewModel?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            if let workout = viewModel.workout {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header(workout)
                    if viewModel.canResume {
                        resumeButton
                    }
                    ForEach(workout.exercises.filter { !$0.completedSets.isEmpty }) { exercise in
                        exerciseCard(exercise)
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(TermExplanations.oneRepMax)
                            .font(.footnote)
                            .foregroundStyle(Color.liftraSecondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
        }
        .background(Color.liftraBackground)
        .navigationTitle(Text(viewModel.workout?.startedAt.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)) ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.workout?.isShareable == true {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share", systemImage: "square.and.arrow.up") { share = viewModel.makeShare() }
                        .disabled(viewModel.isBusy)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Delete Workout", systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .sheet(item: $share) { WorkoutShareView(viewModel: $0) }
        .confirmationDialog("Delete this workout?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) {
                Task {
                    await viewModel.delete()
                    if viewModel.isDeleted {
                        onDeleted()
                        dismiss()
                    }
                }
            }
        } message: {
            Text("Its sets will also be removed from your history and analytics. This can't be undone.")
        }
        .errorAlert($viewModel.errorMessage)
        .task { await viewModel.load() }
    }

    private var resumeButton: some View {
        Button {
            Task {
                guard await viewModel.resume() else { return }
                // 続きを始めた記録は、もう一度終えるまで履歴から外れる。
                dismiss()
                onResumed()
            }
        } label: {
            Label("Continue Recording", systemImage: "play.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.liftraInk)
        .disabled(viewModel.isBusy)
    }

    private func header(_ workout: Workout) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(workout.name)
                    .font(.largeTitle.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(workout.startedAt.formatted(.dateTime.hour().minute()))
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            let volume = WorkoutFormat.volume(workout.workingVolumeKg(weightMeaning: viewModel.weightMeaning(of:)))
            let stats = [
                (LocalizedStringResource("Sets"), "\(workout.workingSetCount)", ""),
                (LocalizedStringResource("Total Weight"), volume.value, volume.unit),
            ]
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
                : AnyLayout(HStackLayout(spacing: Spacing.m))
            layout {
                ForEach(stats.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(stats[index].0)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.liftraSecondaryText)
                        MetricText(value: stats[index].1, unit: stats[index].2, valueFont: .title.weight(.black).width(.condensed).italic())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .liftraCard()
        }
        .padding(.top, Spacing.s)
    }

    private func exerciseCard(_ exercise: WorkoutExercise) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text(exercise.exerciseName)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            if let note = exercise.note {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Workout Note")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.liftraSecondaryText)
                    Text(note)
                        .font(.subheadline)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            VStack(spacing: 0) {
                ForEach(Array(exercise.completedSets.enumerated()), id: \.element.id) { index, set in
                    SetDetailRow(
                        number: index + 1,
                        set: set,
                        marks: viewModel.recordMarks[set.id] ?? [],
                        showsEstimate: !dynamicTypeSize.isAccessibilitySize && viewModel.weightMeaning(of: exercise.exerciseID) != .assistance
                    )
                    if index < exercise.completedSets.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .liftraCard()
    }
}

private struct SetDetailRow: View {
    let number: Int
    let set: WorkoutSet
    let marks: Set<PersonalRecordKind>
    let showsEstimate: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.m) {
            SetTypeChip(number: number, type: set.setType)
            valueLayout {
                Text(valueText)
                    .font(.liftraNumber(.body))
                    .foregroundStyle(set.setType == .warmup ? Color.liftraSecondaryText : Color.primary)
                if let title = badgeTitle {
                    PersonalRecordBadge(title: title)
                }
            }
            Spacer(minLength: 0)
            if showsEstimate {
                Text(estimateText)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
                    .accessibilityLabel(Text("Estimated 1RM \(estimateText)"))
            }
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: Layout.minTapTarget)
        .background(marks.isEmpty ? Color.clear : Color.liftraSurfaceSunken.opacity(0.6))
        .accessibilityElement(children: .combine)
    }

    /// 文字が大きいと重量と札が横に並ばず画面からはみ出すため、札を重量の下に回す（#136）。
    private var valueLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.m))
    }

    private var valueText: String {
        let reps = set.reps.map { "\($0)" } ?? "—"
        guard let weight = set.weightKg, weight > 0 else { return String(localized: "\(reps) reps") }
        return "\(WorkoutFormat.weight(weight)) kg × \(reps)"
    }

    private var estimateText: String {
        guard set.isWorkingSet, let estimate = set.estimatedOneRepMaxKg else { return "—" }
        return "1RM \(WorkoutFormat.estimate(estimate))"
    }

    private var badgeTitle: LocalizedStringResource? {
        marks.badgeTitle
    }
}

/// セット番号のチップ。ウォームアップ・ドロップ・限界は文字で区別し、色だけに頼らない。
struct SetTypeChip: View {
    let number: Int
    let type: SetType

    var body: some View {
        Text(label)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(type == .warmup ? Color.liftraWarmup : Color.liftraSecondaryText)
            .frame(minWidth: 28, minHeight: 24)
            .background(type == .warmup ? Color.liftraWarmupFill : Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel(Text(accessibility))
    }

    private var label: String {
        switch type {
        case .warmup: "W"
        case .dropSet: "D"
        case .failure: "F"
        case .normal: "\(number)"
        }
    }

    private var accessibility: LocalizedStringResource {
        switch type {
        case .warmup: "Warm-up set"
        case .dropSet: "Drop set"
        case .failure: "Set to failure"
        case .normal: "Set \(number)"
        }
    }
}

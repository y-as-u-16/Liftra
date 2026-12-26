import SwiftUI

/// 保存して終えた直後の今日のまとめ（Issue #80）。何をどれだけやったかと、前回を超えたところを返す。
struct WorkoutSummaryView: View {
    let summary: WorkoutSummary
    let isBusy: Bool
    let onClose: () -> Void
    let onResume: () -> Void
    let canShare: Bool
    let makeShare: () -> WorkoutShareViewModel?
    let routineAdditions: RoutineAdditions?
    let onAddToRoutine: (RoutineAdditions.Item) -> Void
    @State private var share: WorkoutShareViewModel?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    if let routineAdditions {
                        RoutineAdditionsSection(additions: routineAdditions, isBusy: isBusy, onAdd: onAddToRoutine)
                    }
                    records
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .navigationTitle("Today's Summary")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: Spacing.xs) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: Spacing.s))
                        : AnyLayout(HStackLayout(spacing: Spacing.s))
                    layout {
                        if canShare {
                            shareButton
                        }
                        Button("Done", action: onClose)
                            .buttonStyle(.liftraPrimary)
                    }
                    Button("Continue Recording", systemImage: "play.fill", action: onResume)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
                        .contentShape(Rectangle())
                }
                .disabled(isBusy)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.s)
                .background(.bar)
            }
            .sheet(item: $share) { WorkoutShareView(viewModel: $0) }
            // 記録画面から丸ごと差し替わるため、知らせないと VoiceOver の位置が消えた要素に取り残される。
            .onAppear { AccessibilityNotification.ScreenChanged(nil).post() }
        }
    }

    private var shareButton: some View {
        Button { share = makeShare() } label: {
            Label("Share", systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity, minHeight: Layout.primaryButtonHeight)
        }
        .buttonStyle(.liftraInk)
    }

    private var header: some View {
        let volume = WorkoutFormat.volume(summary.totalVolumeKg)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            Label("Workout saved", systemImage: "checkmark.seal.fill")
                .font(.subheadline.bold())
                .foregroundStyle(Color.liftraVoiceText)
            Text(summary.name)
                .font(.largeTitle.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Divider()
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Total Volume")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.liftraSecondaryText)
                MetricText(value: volume.value, unit: volume.unit,
                           valueFont: .liftraNumber(.largeTitle, weight: .heavy).italic().width(.expanded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .accessibilityElement(children: .combine)
            Divider()
            stats
        }
        .padding(Spacing.xs)
        .liftraCard()
        .environment(\.colorScheme, .dark)
        .padding(.top, Spacing.l)
    }

    private var stats: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.s))
        return layout {
            stat("Sets", value: "\(summary.setCount)")
            stat("Exercise Count", value: "\(summary.exerciseCount)")
            stat("Time", value: WorkoutFormat.durationText(summary.duration))
        }
    }

    private func stat(_ title: LocalizedStringResource, value: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: value)
                .font(.liftraNumber(.title3, weight: .bold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(0.65)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var records: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Personal Records")
            if summary.records.isEmpty {
                Text("When you beat a previous best, it shows up here.")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(summary.records, id: \.exerciseID) { record in
                        recordRow(record)
                        if record.exerciseID != summary.records.last?.exerciseID {
                            Divider()
                        }
                    }
                }
                .liftraCard()
                if summary.records.contains(where: { $0.kinds.contains(.estimatedOneRepMax) && !$0.kinds.contains(.maxWeight) }) {
                    Text(TermExplanations.oneRepMax)
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func recordRow(_ record: PersonalRecordEvent) -> some View {
        // 文字が大きいと種目名と札が横に並ばず、名前が細切れに折り返すため、札を下に回す（#136）。
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout())
        return layout {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "trophy.fill")
                    .font(.headline)
                    // 自己ベストは朱にしない（ui-spec 1章）。主ボタンの朱と競わせない。
                    .foregroundStyle(Color.liftraInk)
                    .frame(width: 38, height: 38)
                    .background(Color.liftraSurfaceSunken, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exerciseName)
                    .font(.body.weight(.semibold))
                if let reps = record.reps {
                    Text(SetMessages.summary(weightKg: record.weightKg, reps: reps))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            if let title = record.kinds.badgeTitle {
                PersonalRecordBadge(title: title)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }
}

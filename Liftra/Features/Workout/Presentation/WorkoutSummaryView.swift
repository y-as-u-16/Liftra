import SwiftUI

/// 保存して終えた直後の今日のまとめ（Issue #80）。何をどれだけやったかと、前回を超えたところを返す。
struct WorkoutSummaryView: View {
    let summary: WorkoutSummary
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    stats
                    records
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .navigationTitle("Today's Summary")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Done", action: onClose)
                    .buttonStyle(.liftraPrimary)
                    .padding(.horizontal, Spacing.l)
                    .padding(.bottom, Spacing.s)
            }
            // 記録画面から丸ごと差し替わるため、知らせないと VoiceOver の位置が消えた要素に取り残される。
            .onAppear { AccessibilityNotification.ScreenChanged(nil).post() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label("Workout saved", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(Color.liftraSecondaryText)
            Text(summary.name)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, Spacing.l)
    }

    private var stats: some View {
        let volume = WorkoutFormat.volume(summary.totalVolumeKg)
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible())]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.m) {
            stat("Total Volume", value: volume.value, unit: volume.unit)
            stat("Sets", value: "\(summary.setCount)", unit: "")
            stat("Exercise Count", value: "\(summary.exerciseCount)", unit: "")
            stat("Time", value: WorkoutFormat.durationText(summary.duration), unit: "")
        }
    }

    private func stat(_ title: LocalizedStringResource, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            MetricText(value: value, unit: unit, valueFont: .liftraNumber(.title3, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftraCard()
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.exerciseName)
                    .font(.body.weight(.semibold))
                if let weight = record.weightKg, let reps = record.reps {
                    Text("\(SetMessages.weightText(weight)) kg × \(reps) reps")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
            Spacer()
            if let title = record.kinds.badgeTitle {
                PersonalRecordBadge(title: title)
            }
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }
}

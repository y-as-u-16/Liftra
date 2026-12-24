import SwiftUI

enum WorkoutShareFormat: CaseIterable, Hashable {
    /// X・Instagram の投稿。どちらでも切り抜かれずに全体が見える縦長。
    case post
    case story

    static let exportScale: CGFloat = 3

    var size: CGSize {
        switch self {
        case .post: CGSize(width: 360, height: 450)
        case .story: CGSize(width: 360, height: 640)
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .post: "Post 4:5"
        case .story: "Story 9:16"
        }
    }

    /// ストーリーズは上下に投稿者名や返信欄が重なるため、中身を置かずに空ける。
    fileprivate var topPadding: CGFloat {
        switch self {
        case .post: 22
        case .story: 98
        }
    }
}

extension WorkoutShare {
    private static let rowLimit = 5
    /// 人体図を出さない日は、その分の高さを種目に使う。
    private static let rowLimitWithoutFigure = 10

    /// 画像に1行ずつ出す種目。あふれるときは、最後の1行を「ほか◯種目」に使う。
    var listedEntries: ArraySlice<Entry> {
        let limit = muscles.isEmpty ? Self.rowLimitWithoutFigure : Self.rowLimit
        return entries.prefix(entries.count > limit ? limit - 1 : limit)
    }

    var unlistedEntries: [Entry] { Array(entries.dropFirst(listedEntries.count)) }
}

/// 共有する画像そのもの（Issue #131）。同じ記録がいつも同じ画像になるよう、
/// アプリの外観・文字サイズの設定に従わず、色と大きさを固定する。
struct WorkoutShareCard: View {
    let share: WorkoutShare
    let format: WorkoutShareFormat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if share.muscles.isEmpty {
                HStack(alignment: .bottom) {
                    ForEach(metrics.indices, id: \.self) { index in
                        metrics[index].frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 14)
            } else {
                HStack(spacing: 18) {
                    ExerciseMuscleFigure(targets: share.muscles, outline: Color.white.opacity(0.22))
                        .frame(width: 186, height: 178)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(metrics.indices, id: \.self) { metrics[$0] }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 10)
            }
            exerciseList
        }
        .foregroundStyle(Color.liftraInk)
        .padding(.horizontal, 22)
        .padding(.top, format.topPadding)
        .frame(width: format.size.width, height: format.size.height, alignment: .top)
        .background(Color.liftraBackground)
        .clipped()
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.legibilityWeight, .regular)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(WorkoutShareText.date(share.date))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.liftraSecondaryText)
                Spacer()
                Text(verbatim: "LIFTRA")
                    .font(.system(size: 13, weight: .black).width(.expanded).italic())
            }
            Text(share.name)
                .font(.system(size: 27, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(height: 33)
        }
    }

    /// 自重だけの日は総重量が 0 kg になり、何もしていないように見えるため出さない。
    private var metrics: [ShareMetric] {
        let sets = "\(share.setCount)"
        let time = ShareMetric(value: WorkoutFormat.durationText(share.duration), label: "Time")
        guard share.totalVolumeKg > 0 else {
            return [
                ShareMetric(value: sets, label: "Sets", size: 36),
                ShareMetric(value: "\(share.entries.count)", label: "Exercise Count"),
                time,
            ]
        }
        let volume = WorkoutFormat.volume(share.totalVolumeKg)
        return [
            ShareMetric(value: volume.value, unit: volume.unit, label: "Total Volume", size: 36),
            ShareMetric(value: sets, label: "Sets"),
            time,
        ]
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Exercises")
                Spacer()
                Text("Top Set")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.liftraSecondaryText)
            Rectangle()
                .fill(Color.white.opacity(0.25))
                .frame(height: 1)
                .padding(.vertical, 5)
            VStack(alignment: .leading, spacing: 7) {
                ForEach(share.listedEntries) { ShareExerciseRow(entry: $0) }
                if !share.unlistedEntries.isEmpty {
                    Text(WorkoutShareText.unlisted(share.unlistedEntries))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.liftraSecondaryText)
                        .frame(height: ShareExerciseRow.height)
                }
            }
        }
        .padding(.top, 12)
    }
}

private struct ShareMetric: View {
    let value: String
    var unit = ""
    let label: LocalizedStringResource
    var size: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: size, weight: .black).width(.condensed).italic())
                if !unit.isEmpty {
                    Text(unit).font(.system(size: 14, weight: .bold))
                }
            }
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

private struct ShareExerciseRow: View {
    static let height: CGFloat = 18

    let entry: WorkoutShare.Entry

    var body: some View {
        HStack(spacing: 6) {
            Text(entry.name)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            if entry.isPersonalRecord {
                Text("PR")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.liftraOnPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.liftraInk, in: Capsule())
                    .fixedSize()
            }
            Spacer(minLength: 4)
            Text(WorkoutShareText.topSet(entry))
                .font(.system(size: 15, weight: .black).width(.condensed).italic())
                .fixedSize()
        }
        .frame(height: Self.height)
    }
}

import SwiftUI

struct MonthCalendarView: View {
    let month: TrainingMonth
    let today: Date
    let selectedDay: Date?
    let calendar: Calendar
    let onSelect: (Date) -> Void

    @ScaledMetric(relativeTo: .body) private var cellHeight: CGFloat = 40
    private var dayHeight: CGFloat { min(max(cellHeight, Layout.minTapTarget), 64) }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 7)

    var body: some View {
        VStack(spacing: Spacing.s) {
            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index])
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.liftraSecondaryText)
                        .accessibilityHidden(true)
                }
                ForEach(0..<month.leadingBlankDays, id: \.self) { _ in
                    Color.clear.frame(height: dayHeight).accessibilityHidden(true)
                }
                ForEach(month.days, id: \.self) { day in
                    DayCell(
                        day: day,
                        workoutCount: month.workouts(on: day).count,
                        isToday: calendar.isDate(day, inSameDayAs: today),
                        isFuture: day > today,
                        isSelected: selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false,
                        height: dayHeight,
                        calendar: calendar
                    ) { onSelect(day) }
                }
            }
            // 7列は画面幅で決まるため、文字だけ大きくしても数字がセルからあふれる。
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }
}

private struct DayCell: View {
    let day: Date
    let workoutCount: Int
    let isToday: Bool
    let isFuture: Bool
    let isSelected: Bool
    let height: CGFloat
    let calendar: Calendar
    let action: () -> Void

    private var isTrained: Bool { workoutCount > 0 }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.liftraNumber(.callout, weight: isTrained || isToday ? .bold : .regular))
                    .foregroundStyle(foreground)
                    .frame(maxWidth: .infinity, minHeight: height)
                    .background {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isTrained ? Color.liftraInk : Color.liftraSurface)
                            .padding(3)
                    }
                    // 色だけだと色覚によっては見分けられず、ダークでは塗りの上の朱が薄い。形でも示す。
                    .overlay(alignment: .bottom) {
                        if isToday {
                            Capsule()
                                .fill(Color.liftraVoice)
                                .frame(width: 14, height: 3)
                                .padding(.bottom, 7)
                        }
                    }
                    // 選択の輪は塗りの外側に離して描く。塗りと同じ黒でも、トレーニングした日を選んだと分かるように。
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 15).strokeBorder(Color.liftraInk, lineWidth: 2)
                        }
                    }
                if workoutCount > 1 {
                    Text("\(workoutCount)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 4)
                        .background(Color.liftraSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.liftraInk, lineWidth: 1))
                        .foregroundStyle(Color.liftraInk)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // 今日を点で示すと「記録あり」の印と見分けにくかった（Issue #80）。数字の色と下線で示す。
    // 塗りの上は朱の数字だとダークで読みにくいため、塗りの日の文字色のままにする。
    private var foreground: Color {
        if isTrained { return .liftraOnPrimary }
        if isToday { return .liftraVoiceText }
        return isFuture ? .liftraSecondaryText : .primary
    }

    private var accessibilityText: String {
        let date = day.formatted(.dateTime.month(.wide).day().weekday(.wide))
        let status = isTrained
            ? String(localized: "\(workoutCount) workouts")
            : String(localized: "No workout")
        return isToday ? "\(String(localized: "Today")), \(date), \(status)" : "\(date), \(status)"
    }
}

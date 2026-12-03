import SwiftUI

/// 記録画面を最小化している間、ホーム以外のタブの下に出す実施中バー。ホームには再開カードがあるので出さない。
struct ActiveWorkoutAccessory: ViewModifier {
    let workout: Workout?
    let isEnabled: Bool
    let onOpen: () -> Void

    func body(content: Content) -> some View {
        // isEnabled で出し入れできる版は iOS 26.1 から。それより前はホームの再開カードで足りる。
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled && workout != nil) {
                if let workout {
                    ActiveWorkoutAccessoryRow(workout: workout, onOpen: onOpen)
                }
            }
        } else {
            content
        }
    }
}

private struct ActiveWorkoutAccessoryRow: View {
    let workout: Workout
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Spacing.s) {
                Circle()
                    .fill(Color.liftraVoice)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(workout.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(workout.startedAt, style: .timer)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            .padding(.horizontal, Spacing.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        // combine の後でラベルを差し替えるとタイマーが読まれなくなるため、経過時間は値として残す。
        .accessibilityLabel(Text("Workout in progress: \(workout.name)"))
        .accessibilityValue(Text(workout.startedAt, style: .timer))
        .accessibilityHint(Text("Opens the workout."))
    }
}

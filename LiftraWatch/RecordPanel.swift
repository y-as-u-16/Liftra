import SwiftUI

/// 次のセットの重量と回数を Digital Crown で合わせて記録する。合わせなければ1タップで記録できる。
struct RecordPanel: View {
    private enum Field: Hashable {
        case weight
        case reps
    }

    /// iPhone の記録画面と同じ刻みと範囲。範囲外は iPhone が弾くので、ここでは回せる幅だけを決める。
    private static let weightStepKg = 2.5
    private static let weightRange = 0.0...1000.0
    private static let repsRange = 1.0...999.0

    let next: WatchSnapshot.UpcomingSet
    let perform: (WatchCommand.Action) -> Void

    @State private var weightKg: Double?
    @State private var reps: Double?
    @FocusState private var focus: Field?

    init(next: WatchSnapshot.UpcomingSet, perform: @escaping (WatchCommand.Action) -> Void) {
        self.next = next
        self.perform = perform
        _weightKg = State(initialValue: next.weightKg)
        _reps = State(initialValue: next.reps.map(Double.init))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            HStack(spacing: 6) {
                ValueField(title: "Weight", value: weightText, unit: "kg", isFocused: focus == .weight)
                    .focusable()
                    .focused($focus, equals: .weight)
                    .digitalCrownRotation(
                        crown($weightKg, default: Self.weightRange.lowerBound),
                        from: Self.weightRange.lowerBound,
                        through: Self.weightRange.upperBound,
                        by: Self.weightStepKg,
                        sensitivity: .low
                    )
                    .onTapGesture { focus = .weight }
                    .accessibilityAdjustableAction { direction in
                        weightKg = Self.adjusted(weightKg, direction, step: Self.weightStepKg, in: Self.weightRange)
                    }
                ValueField(title: "Reps", value: repsText, unit: "reps", isFocused: focus == .reps)
                    .focusable()
                    .focused($focus, equals: .reps)
                    .digitalCrownRotation(
                        crown($reps, default: Self.repsRange.lowerBound),
                        from: Self.repsRange.lowerBound,
                        through: Self.repsRange.upperBound,
                        by: 1,
                        sensitivity: .low
                    )
                    .onTapGesture { focus = .reps }
                    .accessibilityAdjustableAction { direction in
                        reps = Self.adjusted(reps, direction, step: 1, in: Self.repsRange)
                    }
            }
            Button("Log Set", action: record)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(weightKg == nil || reps == nil)
            if let previousText = next.previousText {
                Text(previousText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .defaultFocus($focus, .weight)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            // セット数と横に並ぶため幅が狭い。行数を絞ると長い種目名が切れるので、スクロールに任せて折り返す。
            Text(next.exercise.name)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text(next.progressText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var weightText: String? {
        weightKg?.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    private var repsText: String? {
        reps.map { Int($0.rounded()).formatted(.number.grouping(.never)) }
    }

    private func record() {
        guard let weightKg, let reps else { return }
        perform(.logSet(next.exercise, kind: next.kind, weightKg: weightKg, reps: Int(reps.rounded())))
    }

    /// 値が決まっていない間は「–」を出し、回し始めたら下限から数える。
    private func crown(_ value: Binding<Double?>, default initial: Double) -> Binding<Double> {
        Binding(get: { value.wrappedValue ?? initial }, set: { value.wrappedValue = $0 })
    }

    private static func adjusted(
        _ value: Double?,
        _ direction: AccessibilityAdjustmentDirection,
        step: Double,
        in range: ClosedRange<Double>
    ) -> Double? {
        guard let value else { return range.lowerBound }
        switch direction {
        case .increment: return min(value + step, range.upperBound)
        case .decrement: return max(value - step, range.lowerBound)
        @unknown default: return value
        }
    }
}

private struct ValueField: View {
    let title: LocalizedStringKey
    let value: String?
    let unit: LocalizedStringKey
    let isFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(verbatim: value ?? "–")
                .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
            Text(unit)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(.quaternary, in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.white, lineWidth: isFocused ? 2 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(value.map { Text(verbatim: "\($0) ") + Text(unit) } ?? Text("Not set"))
    }
}

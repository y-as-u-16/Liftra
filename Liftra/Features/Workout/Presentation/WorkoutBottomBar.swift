import SwiftUI

/// トレーニング中画面の下部バー。次のセット・休憩・全完了のどれかを常に出す（docs/ui-spec-phase4.md 5章）。
struct WorkoutBottomBar: View {
    let viewModel: ActiveWorkoutViewModel
    let onAddExercise: () -> Void
    let onFinish: () -> Void
    @AppStorage("restTimerTipDismissed") private var isRestTimerTipDismissed = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // 休憩の残りと終了の切り替えに毎秒の時刻が要る。連打を取りこぼさないよう、保存中も押せるままにする。
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let state = viewModel.barState(at: context.date)
            panel(for: state, now: context.date)
                .padding(Spacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                // 表の上に浮くパネルなのでガラスにする。不透明のカードだと暗いモードで背景に溶けて境目が見えなかった。
                // 休憩中は明るいモードでも暗い面にする。色付けしないと白い表が透けて灰色に濁り、薄い文字が読めなかった。
                .liftraGlass(in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous), tint: panelTint(for: state))
                .environment(\.colorScheme, panelScheme(for: state))
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.s)
        }
    }

    private func panelTint(for state: WorkoutBarState) -> Color? {
        if case .rest = state { return Color.black.opacity(0.72) }
        // 色が無いと表の数字が透けて、パネルの小さい補足の文字と重なる。
        return Color.liftraSurface.opacity(0.85)
    }

    private func panelScheme(for state: WorkoutBarState) -> ColorScheme {
        if case .rest = state { return .dark }
        return colorScheme
    }

    @ViewBuilder
    private func panel(for state: WorkoutBarState, now: Date) -> some View {
        switch state {
        case .empty:
            Button("Add Exercise", systemImage: "plus", action: onAddExercise)
                .buttonStyle(.liftraPrimary)
        case .next(let next):
            VStack(alignment: .leading, spacing: Spacing.m) {
                if viewModel.suggestsRestTimer && !isRestTimerTipDismissed {
                    RestTimerTip(
                        onEnable: {
                            // 後で設定から切っても、もう勧めない。
                            isRestTimerTipDismissed = true
                            Task { await viewModel.enableRestTimer() }
                        },
                        onDismiss: { isRestTimerTipDismissed = true }
                    )
                }
                NextSetPanel(
                    next: next,
                    previous: viewModel.previousOfNextSet,
                    suggestedWeight: viewModel.suggestedWeightForNextSet,
                    canUndoSuggestion: viewModel.canUndoSuggestedWeight,
                    onApplySuggestion: {
                        Task {
                            await viewModel.applySuggestedWeight()
                            guard let weight = viewModel.workout?.nextSet?.set.weightKg else { return }
                            AccessibilityNotification.Announcement(
                                String(localized: "Changed the remaining sets to \(SetMessages.weightText(weight)) kg")
                            ).post()
                        }
                    },
                    onUndoSuggestion: { Task { await viewModel.undoSuggestedWeight() } },
                    onWeight: { steps in Task { await viewModel.adjustNextWeight(by: steps) } },
                    onReps: { delta in Task { await viewModel.adjustNextReps(by: delta) } },
                    onEnterWeight: { text in Task { await viewModel.setNextWeight(text) } },
                    onEnterReps: { text in Task { await viewModel.setNextReps(text) } },
                    allowsBodyweight: viewModel.nextSetAllowsBodyweight,
                    canRecord: viewModel.canRecordNext,
                    onRecord: { Task { await viewModel.recordNext() } }
                )
            }
        case .rest(let rest):
            RestPanel(
                rest: rest,
                next: viewModel.workout?.nextSet,
                previous: viewModel.previousOfNextSet,
                now: now,
                onExtend: { Task { await viewModel.extendRest() } },
                onSkip: { Task { await viewModel.skipRest() } }
            )
        case .allDone:
            AllDonePanel(
                onAddSet: { Task { await viewModel.addSetToActiveExercise() } },
                onAddExercise: onAddExercise,
                onFinish: onFinish
            )
        case .noSets(let exercise):
            NoSetsPanel(
                exerciseName: exercise.exerciseName,
                onAddSet: { Task { await viewModel.addSet(to: exercise) } },
                onAddExercise: onAddExercise
            )
        }
    }
}

/// 設計書 11 章「タイマー終了で触覚」。通知はアプリを開いている間は鳴らないため、画面側で知らせる。
struct RestEndFeedback: ViewModifier {
    let endsAt: Date?
    @State private var finishedAt: Date?

    func body(content: Content) -> some View {
        content
            .task(id: endsAt) {
                guard let endsAt else { return }
                let wait = endsAt.timeIntervalSinceNow
                guard wait > 0 else { return }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                finishedAt = endsAt
                AccessibilityNotification.Announcement(String(localized: RestMessages.notificationTitle)).post()
            }
            .sensoryFeedback(.success, trigger: finishedAt)
    }
}

private struct NextSetPanel: View {
    let next: NextSet
    let previous: WorkoutSet?
    let suggestedWeight: Double?
    let canUndoSuggestion: Bool
    let onApplySuggestion: () -> Void
    let onUndoSuggestion: () -> Void
    let onWeight: (Int) -> Void
    let onReps: (Int) -> Void
    let onEnterWeight: (String) -> Void
    let onEnterReps: (String) -> Void
    let allowsBodyweight: Bool
    let canRecord: Bool
    let onRecord: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var editing: EditingValue?
    @State private var draft = ""

    private enum EditingValue: Identifiable {
        case weight, reps
        var id: Self { self }
    }

    private func beginEditing(_ value: EditingValue) {
        draft = ""
        editing = value
    }

    var body: some View {
        content
            .alert(
                editing == .reps ? Text("Reps") : Text("Weight (kg)"),
                isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
                presenting: editing
            ) { value in
                TextField(value == .reps ? String(localized: "Reps") : String(localized: "Weight (kg)"), text: $draft)
                    .keyboardType(value == .reps ? .numberPad : .decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Done") { value == .reps ? onEnterReps(draft) : onEnterWeight(draft) }
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            header
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s) {
                    PreviousLine(set: previous)
                    Spacer(minLength: 0)
                    suggestionButton
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    PreviousLine(set: previous)
                    suggestionButton
                }
            }
            // 文字が大きいと横に並べた −／＋ が押せないほど縮むため、2段に分ける。
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Spacing.s) { steppers }
            } else {
                HStack(spacing: Spacing.s) { steppers }
            }
            // 空のまま押すとエラーのアラートになり、何が悪いのか分からなかった（Issue #80）。押す前に足りない物を言う。
            if !canRecord {
                (allowsBodyweight ? Text("Enter the reps to record this set.") : Text("Enter the weight and reps to record this set."))
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: onRecord) {
                Label("Record Set", systemImage: "checkmark")
            }
            .buttonStyle(.liftraPrimary)
            .disabled(!canRecord)
        }
        .sensoryFeedback(.impact, trigger: canUndoSuggestion) { _, isUndoable in isUndoable }
    }

    @ViewBuilder
    private var suggestionButton: some View {
        if let suggestedWeight {
            let weight = SetMessages.weightText(suggestedWeight)
            capsuleButton(action: onApplySuggestion) {
                Label("Set remaining to \(weight) kg", systemImage: "arrow.up.right")
            }
            .accessibilityLabel(Text("Set the remaining sets to \(weight) kg"))
            .accessibilityHint(Text("You hit every target last time."))
        } else if canUndoSuggestion {
            capsuleButton(action: onUndoSuggestion) {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .accessibilityLabel(Text("Undo the weight change"))
        }
    }

    private func capsuleButton(action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            label()
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.xs)
                .frame(minHeight: Layout.minTapTarget)
                .background(Color.liftraSurfaceSunken, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var header: some View {
        // 文字が大きいと種目名が数文字で切れるため、何セット目かを下の行に回す。
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.s) { chip; name }
                progress
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: Spacing.s) {
                chip
                name
                Spacer()
                progress
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var chip: some View {
        SetTypeChip(number: next.number ?? 0, type: next.set.setType)
    }

    private var name: some View {
        Text(next.exerciseName)
            .font(.title3.bold())
            .lineLimit(2)
    }

    @ViewBuilder
    private var progress: some View {
        if let number = next.number {
            Text("Set \(number) of \(next.plannedCount)")
                .font(.footnote.bold().monospacedDigit())
                .foregroundStyle(Color.liftraVoiceText)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var steppers: some View {
        ValueStepper(
            title: "Weight (kg)",
            value: next.set.weightKg.map(WorkoutFormat.weight),
            emptyText: allowsBodyweight ? "Bodyweight" : nil,
            unit: "kg",
            onChange: onWeight,
            onEdit: { beginEditing(.weight) }
        )
        ValueStepper(
            title: "Reps",
            value: next.set.reps.map { "\($0)" },
            unit: String(localized: "reps"),
            onChange: onReps,
            onEdit: { beginEditing(.reps) }
        )
    }
}

/// −／＋ で値を1段ずつ変える。長押しで続けて変わり、数字を押すと直接入れられる。VoiceOver では上下スワイプで変えられる。
private struct ValueStepper: View {
    private static let placeholder = "—"

    let title: LocalizedStringResource
    let value: String?
    var emptyText: LocalizedStringResource?
    let unit: String
    let onChange: (Int) -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            stepButton(systemImage: "minus", delta: -1)
            Button(action: onEdit) {
                display
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            stepButton(systemImage: "plus", delta: 1)
        }
        .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(1)
            case .decrement: onChange(-1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: Text("Enter a value"), onEdit)
    }

    @ViewBuilder
    private var display: some View {
        if value == nil, let emptyText {
            Text(emptyText)
                .font(.headline)
                .foregroundStyle(Color.liftraSecondaryText)
        } else {
            MetricText(value: value ?? Self.placeholder, unit: unit, valueFont: .liftraNumber(.title3, weight: .bold))
        }
    }

    // 空欄の「—」をそのまま渡すと「ダッシュ kg」と読まれる。
    private var accessibilityValue: Text {
        guard let value else { return emptyText.map { Text($0) } ?? Text("Not entered") }
        return Text(verbatim: "\(value) \(unit)")
    }

    private func stepButton(systemImage: String, delta: Int) -> some View {
        Button {
            onChange(delta)
        } label: {
            Image(systemName: systemImage)
                .font(.headline)
                .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 前回の値が無いと 2.5 kg から何十回も押すことになるため、押し続けると繰り返す。
        .buttonRepeatBehavior(.enabled)
    }
}

/// 休憩タイマーは初期値がオフなので、記録した後に一度だけ存在を知らせる（Issue #78）。
private struct RestTimerTip: View {
    let onEnable: () -> Void
    let onDismiss: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 文字が大きいと横並びでは文言の幅が数文字になるため、ボタンを下の段に回す。
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    message
                    HStack(spacing: Spacing.s) { buttons }
                }
            } else {
                HStack(alignment: .center, spacing: Spacing.s) {
                    message.frame(maxWidth: .infinity, alignment: .leading)
                    buttons
                }
            }
        }
        .padding(.bottom, Spacing.s)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var message: some View {
        Label("Want a rest timer after each set?", systemImage: "timer")
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Turn On", action: onEnable)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(Color.liftraInk)
            .frame(minHeight: Layout.minTapTarget)
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Not now"))
    }
}

private struct RestPanel: View {
    let rest: RestTimer
    let next: NextSet?
    let previous: WorkoutSet?
    let now: Date
    let onExtend: () -> Void
    let onSkip: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var remainingFraction: Double {
        let total = rest.endsAt.timeIntervalSince(rest.startedAt)
        guard total > 0 else { return 0 }
        return min(max(rest.remaining(at: now) / total, 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if dynamicTypeSize.isAccessibilitySize {
                info
                HStack(spacing: Spacing.s) { buttons }
            } else {
                HStack(spacing: Spacing.s) {
                    info
                    Spacer(minLength: 0)
                    buttons
                }
                if next != nil {
                    Divider()
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(RestMessages.next(next))
                            .font(.subheadline.bold().monospacedDigit())
                            .lineLimit(2)
                        PreviousLine(set: previous)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var info: some View {
        HStack(spacing: Spacing.m) {
            ZStack {
                Circle().stroke(Color.liftraHairline, lineWidth: 4)
                Circle().trim(from: 0, to: remainingFraction)
                    .stroke(Color.liftraVoice, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "timer").font(.system(size: 18, weight: .bold))
            }
            .frame(width: 38, height: 38)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Rest")
                    .font(.caption.bold())
                    .textCase(.uppercase)
                    .foregroundStyle(Color.liftraSecondaryText)
                Text(timerInterval: now...rest.endsAt, countsDown: true)
                    .font(.liftraNumber(.largeTitle, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.56)
            }
        }
        .accessibilityElement(children: .combine)
        // 画面から省いた次のセットの案内も、読み上げには残す。
        .accessibilityValue(dynamicTypeSize.isAccessibilitySize && next != nil ? Text(RestMessages.next(next)) : Text(verbatim: ""))
    }

    @ViewBuilder
    private var buttons: some View {
        Button(action: onExtend) {
            Text("+30s")
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .padding(.horizontal, Spacing.m)
                .frame(minWidth: 64, minHeight: Layout.minTapTarget)
                .sunkenControl()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("+30 seconds"))
        // 休憩中の朱は残量の線だけにする。スキップまで朱だと、いま見るべきものが分からない（ui-spec 5章）。
        Button("Skip", action: onSkip)
            .buttonStyle(.liftraInk)
            .accessibilityLabel(Text("Skip rest"))
    }
}

private struct AllDonePanel: View {
    let onAddSet: () -> Void
    let onAddExercise: () -> Void
    let onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Label("All planned sets are done.", systemImage: "checkmark.circle.fill")
                .font(.headline)
            // 予定を終えた後に続ける人は、同じ種目のセットより次の種目を足すことが多い。
            ContinueButtons(onAddSet: onAddSet, onAddExercise: onAddExercise)
            Button(action: onFinish) {
                Text("Finish").frame(maxWidth: .infinity)
            }
            .buttonStyle(.liftraInk)
        }
    }
}

private struct NoSetsPanel: View {
    let exerciseName: String
    let onAddSet: () -> Void
    let onAddExercise: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Label("\(exerciseName) has no sets yet.", systemImage: "plus.circle")
                .font(.headline)
            ContinueButtons(onAddSet: onAddSet, onAddExercise: onAddExercise)
        }
    }
}

/// 大きい文字では横に2つ並べると名前が切れるため縦に積む。下部バーはスクロールしないので省略されると読めない。
private struct ContinueButtons: View {
    let onAddSet: () -> Void
    let onAddExercise: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.s))
            : AnyLayout(HStackLayout(spacing: Spacing.s))
        layout {
            SunkenButton(title: "Add Set", systemImage: "plus", action: onAddSet)
            SunkenButton(title: "Next Exercise", systemImage: "plus.rectangle.on.rectangle", action: onAddExercise)
        }
    }
}

private struct SunkenButton: View {
    let title: LocalizedStringResource
    let systemImage: String
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: systemImage) }
                .font(.headline)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
                .sunkenControl()
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    /// 沈んだ面のボタン。面ごと押せるように、背景と当たり判定をラベルの内側に付ける。
    func sunkenControl() -> some View {
        foregroundStyle(Color.primary)
            .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

/// 前回の同じセット。表の「前回」列に目を移さずに済むよう、下部バーにも出す。
private struct PreviousLine: View {
    let set: WorkoutSet?

    var body: some View {
        if let set, let reps = set.reps {
            Text(SetMessages.previous(weightKg: set.weightKg, reps: reps))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color.liftraSecondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

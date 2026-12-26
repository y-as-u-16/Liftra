import SwiftUI

enum SetField: Hashable {
    case weight(UUID)
    case reps(UUID)
    /// 種目（WorkoutExercise）の今日のメモ。
    case note(UUID)
}

private enum SetColumn {
    static let set: CGFloat = 40
    static let weight: CGFloat = 72
    static let reps: CGFloat = 56
    static let inputs: CGFloat = weight + Spacing.s + reps
    static let check: CGFloat = Layout.minTapTarget
}

/// 表の見出し。文字が大きいと列幅に収まらず「セ…」と切れるため、そのときは行の側に単位を出して見出しを省く。
struct SetTableHeader: View {
    var body: some View {
        HStack(spacing: Spacing.s) {
            Text("Set").frame(width: SetColumn.set, alignment: .leading)
            Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
            Text("Weight").frame(width: SetColumn.weight)
            Text("Reps").frame(width: SetColumn.reps)
            Image(systemName: "checkmark").frame(width: SetColumn.check)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.liftraSecondaryText)
        .accessibilityHidden(true)
    }
}

struct SetTableRow: View {
    let workoutSet: WorkoutSet
    let revision: Int
    let label: String
    let number: Int
    let previous: WorkoutSet?
    let isNext: Bool
    let allowsBodyweight: Bool
    let showsEstimate: Bool
    var focus: FocusState<SetField?>.Binding
    let onSetType: (SetType) -> Void
    let onDelete: () -> Void
    let onComplete: (String, String) -> Void
    let onUncomplete: () -> Void
    let onCommit: (String, String) -> Void

    @State private var weightText = ""
    @State private var repsText = ""
    @State private var weightSelection: TextSelection?
    @State private var repsSelection: TextSelection?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isDone: Bool { workoutSet.completedAt != nil }

    /// この行の重量か回数の欄を編集中か。
    private var isEditing: Bool {
        focus.wrappedValue == .weight(workoutSet.id) || focus.wrappedValue == .reps(workoutSet.id)
    }

    private func commitIfChanged() {
        let saved = (Self.weightText(workoutSet.weightKg), Self.repsText(workoutSet.reps))
        guard (weightText, repsText) != saved else { return }
        // 「80.」のように表記だけ違う値は保存しても値が変わらず onChange が来ないため、ここで表記を揃える。
        let sameWeight = Self.matches(weightText, saved: workoutSet.weightKg, parse: ActiveWorkoutViewModel.parseWeight)
        let sameReps = Self.matches(repsText, saved: workoutSet.reps) { Int($0) }
        if sameWeight && sameReps {
            syncFromSet()
            return
        }
        onCommit(weightText, repsText)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedLayout
            } else {
                rowLayout
            }
        }
        .listRowBackground(rowBackground)
        .onAppear { if !isEditing { syncFromSet() } }
        // 保存値の重量・回数が変わったときだけ表示を合わせる。種類の切り替えなどで入力途中の値を消さないため。
        // 編集中の行も、まだ打っていない欄は合わせる。引き継いだ重量を、離れるときに古い値で上書きしないため。
        .onChange(of: workoutSet.weightKg) { old, _ in
            if !isEditing { syncFromSet() } else if weightText == Self.weightText(old) { syncWeight() }
        }
        .onChange(of: workoutSet.reps) { old, _ in
            if !isEditing { syncFromSet() } else if repsText == Self.repsText(old) { syncReps() }
        }
        .onChange(of: revision) { _, _ in if !isEditing { syncFromSet() } }
        // 入力欄から離れたら保存する。完了済みの行の修正も、予定の行の入力も失われないように。
        .onChange(of: isEditing) { wasEditing, editing in
            if wasEditing && !editing { commitIfChanged() }
        }
        // 「4」の欄に「5」と打つと「45」になるため、入った時点で全体を選び、打った数字で置き換わるようにする。
        .onChange(of: focus.wrappedValue) { _, field in
            if field == .weight(workoutSet.id) { weightSelection = Self.selectingAll(weightText) }
            if field == .reps(workoutSet.id) { repsSelection = Self.selectingAll(repsText) }
        }
    }

    private var rowLayout: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            typeMenu
                .frame(width: SetColumn.set, height: Layout.minTapTarget, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(previous.flatMap(Self.shortText) ?? "—")
                    .font(.liftraNumber(.subheadline, weight: .regular))
                    .foregroundStyle(Color.liftraSecondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: Layout.minTapTarget)
                previousEstimate
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 0) {
                HStack(spacing: Spacing.s) {
                    weightField.frame(width: SetColumn.weight)
                    repsField.frame(width: SetColumn.reps)
                }
                currentEstimate
                    // 決めないと前回の列と等分した狭い幅で組まれ、大きめの文字で「1RM 14…」と切れる。
                    .frame(width: SetColumn.inputs)
            }
            checkButton
        }
    }

    private var estimates: OneRepMaxComparison {
        OneRepMaxComparison(
            previous: previous,
            weightKg: ActiveWorkoutViewModel.parseWeight(weightText),
            reps: ActiveWorkoutViewModel.parseReps(repsText)
        )
    }

    @ViewBuilder
    private var previousEstimate: some View {
        if showsEstimate, let kg = estimates.previousKg {
            estimateText(kg)
                .foregroundStyle(Color.liftraSecondaryText)
                .accessibilityLabel(Text("Previous estimated 1RM \(WorkoutFormat.estimate(kg))"))
        }
    }

    /// 計算できないときも「—」で場所を取り、打つたびに行の高さが変わらないようにする。
    @ViewBuilder
    private var currentEstimate: some View {
        if showsEstimate {
            let (kg, isImproved) = (estimates.currentKg, estimates.isImproved)
            HStack(spacing: 2) {
                if isImproved { Image(systemName: "arrow.up").font(.caption2.bold()) }
                estimateText(kg)
            }
            .fontWeight(isImproved ? .bold : nil)
            .foregroundStyle(isImproved ? Color.primary : Color.liftraSecondaryText)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Estimated 1RM \(kg.map(WorkoutFormat.estimate) ?? "—")"))
            .accessibilityValue(isImproved ? Text("Higher than last time") : Text(verbatim: ""))
            .accessibilityHidden(kg == nil)
        }
    }

    private func estimateText(_ kg: Double?) -> some View {
        Text(verbatim: "1RM \(kg.map(WorkoutFormat.estimate) ?? "—")")
            .font(.caption.monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.top, 2)
    }

    /// 文字が大きいとき。1段目に種類と前回、2段目に入力欄を置き、欄の幅を広げて重さを縮めずに出す。
    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                typeMenu.frame(minHeight: Layout.minTapTarget)
                VStack(alignment: .leading, spacing: 2) {
                    if let previous, let reps = previous.reps {
                        Text(SetMessages.previous(weightKg: previous.weightKg, reps: reps))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                    previousEstimate
                }
            }
            HStack(spacing: Spacing.xs) {
                weightField.frame(maxWidth: .infinity)
                unit("kg")
                repsField.frame(maxWidth: .infinity)
                unit(String(localized: "reps"))
                checkButton
            }
            currentEstimate
        }
        .padding(.vertical, Spacing.xs)
    }

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.liftraSecondaryText)
            .lineLimit(1)
            .fixedSize()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isDone {
            Color.liftraSurfaceSunken
        } else if isNext {
            // 次に記録する行。色だけに頼らず、左端の太い線でも示す。
            Color.liftraSurface
                .overlay(Color.liftraVoice.opacity(0.11))
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.liftraVoice).frame(width: 4).padding(.vertical, 6)
                }
        } else {
            Color.liftraSurface
        }
    }

    private var typeMenu: some View {
        Menu {
            Picker("Set Type", selection: Binding(get: { workoutSet.setType }, set: onSetType)) {
                ForEach(SetType.menuOrder, id: \.self) { type in
                    Text(type.menuTitle).tag(type)
                }
            }
            Button("Delete Set", systemImage: "trash", role: .destructive, action: onDelete)
        } label: {
            SetTypeChip(number: number, type: workoutSet.setType)
                .frame(minHeight: Layout.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityHint(Text("Choose the set type or delete the set."))
    }

    private var checkButton: some View {
        Button {
            if isDone {
                onUncomplete()
            } else if let missing = missingField {
                focus.wrappedValue = missing
            } else {
                onComplete(weightText, repsText)
            }
        } label: {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title2.weight(.semibold))
                .foregroundStyle(isDone ? Color.liftraInk : (isNext ? Color.liftraVoiceText : Color.liftraSecondaryText))
                .opacity(!isDone && missingField != nil ? 0.5 : 1)
                .frame(width: SetColumn.check, height: Layout.minTapTarget)
        }
        .buttonStyle(.plain)
        // 空のまま記録するとエラーのアラートになり、何が足りないのか分からなかった（Issue #80）。
        // 無効にすると押せない理由も見えないため、押したら足りない欄へ案内する。
        // 左端の線は見えないため、次のセットであることはヒント（読み上げを切れる）ではなく名前に含める。
        .accessibilityLabel(checkLabel)
        .accessibilityHint(!isDone && missingField != nil ? missingHint : Text(verbatim: ""))
    }

    private var missingHint: Text {
        allowsBodyweight ? Text("Enter the reps first.") : Text("Enter the weight and reps first.")
    }

    private var missingField: SetField? {
        let isBodyweight = allowsBodyweight && weightText.trimmingCharacters(in: .whitespaces).isEmpty
        if !isBodyweight, ActiveWorkoutViewModel.parseWeight(weightText) == nil { return .weight(workoutSet.id) }
        if ActiveWorkoutViewModel.parseReps(repsText) == nil { return .reps(workoutSet.id) }
        return nil
    }

    private var checkLabel: Text {
        if isDone { return Text("Set \(label) completed") }
        return isNext ? Text("Complete set \(label), next set") : Text("Complete set \(label)")
    }

    private var weightField: some View {
        numberField(
            $weightText,
            selection: $weightSelection,
            keyboard: .decimalPad,
            field: .weight(workoutSet.id),
            label: "Weight (kg)",
            placeholder: allowsBodyweight ? "Bodyweight" : "Weight (kg)"
        )
    }

    private var repsField: some View {
        numberField($repsText, selection: $repsSelection, keyboard: .numberPad, field: .reps(workoutSet.id), label: "Reps", placeholder: "Reps")
    }

    private func numberField(
        _ text: Binding<String>,
        selection: Binding<TextSelection?>,
        keyboard: UIKeyboardType,
        field: SetField,
        label: LocalizedStringResource,
        placeholder: LocalizedStringResource
    ) -> some View {
        TextField(String(localized: placeholder), text: text, selection: selection)
            .keyboardType(keyboard)
            .focused(focus, equals: field)
            .multilineTextAlignment(.center)
            .font(.liftraNumber(.body, weight: .bold))
            // 横一列の表では列幅が固定なので上限を設ける。文字が大きいときは2段に組み替えて欄を広げる。
            .dynamicTypeSize(...(dynamicTypeSize.isAccessibilitySize ? DynamicTypeSize.accessibility2 : .xxxLarge))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(height: Layout.minTapTarget)
            .frame(maxWidth: .infinity)
            .background(isNext ? Color.liftraSurface : Color.liftraBackground, in: .rect(cornerRadius: 11))
            .overlay {
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(focus.wrappedValue == field ? Color.liftraVoiceText : Color.liftraHairline,
                                  lineWidth: focus.wrappedValue == field ? 2 : 0.7)
                    .allowsHitTesting(false)
            }
            .accessibilityLabel(Text(label))
    }

    private func syncFromSet() {
        syncWeight()
        syncReps()
    }

    // 選択範囲は前の文字列の位置を指すため、文字列を差し替えたら捨てるか選び直す。
    private func syncWeight() {
        weightText = Self.weightText(workoutSet.weightKg)
        weightSelection = focus.wrappedValue == .weight(workoutSet.id) ? Self.selectingAll(weightText) : nil
    }

    private func syncReps() {
        repsText = Self.repsText(workoutSet.reps)
        repsSelection = focus.wrappedValue == .reps(workoutSet.id) ? Self.selectingAll(repsText) : nil
    }

    private static func weightText(_ weightKg: Double?) -> String {
        weightKg.map(SetMessages.weightText) ?? ""
    }

    private static func repsText(_ reps: Int?) -> String {
        reps.map(String.init) ?? ""
    }

    /// 数値として読めない文字は、保存値が空でも同じとみなさない。保存へ回して誤りを知らせるため。
    private static func matches<Value: Equatable>(
        _ text: String, saved: Value?, parse: (String) -> Value?
    ) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return saved == nil }
        guard let value = parse(trimmed) else { return false }
        return value == saved
    }

    private static func selectingAll(_ text: String) -> TextSelection {
        TextSelection(range: text.startIndex..<text.endIndex)
    }

    private static func shortText(_ set: WorkoutSet) -> String? {
        guard let reps = set.reps else { return nil }
        guard let weight = set.weightKg else { return String(localized: "\(reps) reps") }
        return "\(SetMessages.weightText(weight)) × \(reps)"
    }
}

private extension SetType {
    static let menuOrder: [SetType] = [.normal, .warmup, .dropSet, .failure]

    var menuTitle: LocalizedStringResource {
        switch self {
        case .normal: "Normal"
        case .warmup: "Warm-up"
        case .dropSet: "Drop Set"
        case .failure: "To Failure"
        }
    }
}

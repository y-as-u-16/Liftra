import SwiftUI

/// 種目の見出しとセット表の間に出す、今日のメモか前回のメモ（Issue #134）。どちらも無ければ何も出さない。
struct ExerciseNoteRow: View {
    let exercise: WorkoutExercise
    /// 書いている途中の文字。nil なら入力欄を出さない。
    let draft: String?
    let previousNote: String?
    var focus: FocusState<SetField?>.Binding
    /// 欄が出たら焦点を当てる種目。
    @Binding var exerciseToFocus: UUID?
    let onEdit: () -> Void
    let onChange: (String) -> Void
    let onDelete: () -> Void
    /// 入力欄の高さが変わった。
    let onResize: () -> Void

    @State private var showsWholePreviousNote = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let remainingCountThreshold = 20

    var body: some View {
        if let draft {
            editor(draft)
                .listRowBackground(Color.liftraSurface)
        } else if let note = exercise.note {
            saved(note)
                .listRowBackground(Color.liftraSurface)
        } else if let previousNote {
            previous(previousNote)
                .listRowBackground(Color.liftraSurface)
        }
    }

    private var limit: Int { Exercise.noteLimit(replacing: exercise.note) }

    private func editor(_ draft: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            title
                .accessibilityHidden(true)
            TextField(
                "Elbows flared, add 2.5 kg next time…",
                text: Binding(get: { draft }, set: onChange),
                axis: .vertical
            )
            .font(.subheadline)
            .focused(focus, equals: .note(exercise.id))
            .frame(minHeight: Layout.minTapTarget)
            .accessibilityLabel(Text("Today's Note"))
            .onChange(of: draft) { _, newValue in
                guard newValue.count > limit else { return }
                onChange(String(newValue.prefix(limit)))
                AccessibilityNotification.Announcement(String(localized: "The note is at its limit.")).post()
            }
            let remaining = max(limit - draft.count, 0)
            if remaining <= Self.remainingCountThreshold {
                Text("\(remaining) left")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { _ in onResize() }
        .onAppear {
            guard exerciseToFocus == exercise.id else { return }
            exerciseToFocus = nil
            focus.wrappedValue = .note(exercise.id)
        }
    }

    private func saved(_ note: String) -> some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 2) {
                title
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(Color.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
            }
            .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Today's Note: \(note)"))
        .accessibilityHint(Text("Edits today's note."))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // アプリ全体の tint（ダークでは白）が削除ボタンの地に効き、白地に白字になるため赤を明示する。
            Button("Delete", role: .destructive, action: onDelete)
                .tint(.red)
        }
    }

    private func previous(_ note: String) -> some View {
        Button { showsWholePreviousNote.toggle() } label: {
            Text("Last time's note: \(note)")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
                .lineLimit(showsWholePreviousNote || dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // VoiceOver は省略されていても全文を読むため、押して開くものとしては伝えない。
        .accessibilityRemoveTraits(.isButton)
    }

    private var title: some View {
        // List の行では Label のアイコンが固定幅の列に置かれ、文字との間が空きすぎる。
        HStack(spacing: Spacing.xs) {
            Image(systemName: "square.and.pencil")
            Text("Today's Note")
        }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.liftraSecondaryText)
    }
}

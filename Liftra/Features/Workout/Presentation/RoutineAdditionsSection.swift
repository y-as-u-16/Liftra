import SwiftUI

/// まとめ画面で、記録中に足した種目を元のメニューに入れる（Issue #146）。
/// その日だけの種目もあるため自動では入れず、種目ごとに選ばせる。
struct RoutineAdditionsSection: View {
    let additions: RoutineAdditions
    let isBusy: Bool
    let onAdd: (RoutineAdditions.Item) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Add to Your Menu")
            VStack(alignment: .leading, spacing: 0) {
                Text("Not in “\(additions.routineName)” yet. Add the ones you want to see next time.")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Spacing.s)
                ForEach(additions.items) { item in
                    Divider()
                    row(item)
                }
            }
            .liftraCard()
        }
    }

    private func row(_ item: RoutineAdditions.Item) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.s))
        return layout {
            Text(item.exerciseName)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            // 消すと VoiceOver の位置が飛ぶため、入れたあとも同じボタンのまま押せなくする。
            Button { onAdd(item) } label: {
                Label(item.isAdded ? "Added" : "Add", systemImage: item.isAdded ? "checkmark" : "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(item.isAdded ? Color.liftraSecondaryText : Color.primary)
                    .padding(.horizontal, Spacing.m)
                    .frame(minHeight: Layout.minTapTarget)
                    .background(item.isAdded ? Color.clear : Color.liftraSurfaceSunken, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(item.isAdded || isBusy)
            .accessibilityLabel(item.isAdded
                ? Text("Added \(item.exerciseName) to “\(additions.routineName)”")
                : Text("Add \(item.exerciseName) to “\(additions.routineName)”"))
        }
        .padding(.vertical, Spacing.xs)
        .sensoryFeedback(.success, trigger: item.isAdded) { _, isAdded in isAdded }
    }
}

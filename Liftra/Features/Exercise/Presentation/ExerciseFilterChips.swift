import SwiftUI

/// 種目一覧と種目追加のシートで、絞り込みの見た目と操作を揃えるために共有する（Issue #107, #112）。
struct ExerciseFilterChips: View {
    let options: [ExerciseLibraryFilter]
    @Binding var selection: ExerciseLibraryFilter?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                chip("All", filter: nil)
                ForEach(options, id: \.self) { option in
                    chip(option.displayName, filter: option)
                }
            }
        }
    }

    private func chip(_ title: LocalizedStringResource, filter: ExerciseLibraryFilter?) -> some View {
        let isSelected = selection == filter
        return Button {
            selection = isSelected ? nil : filter
        } label: {
            HStack(spacing: Spacing.xs) {
                if isSelected {
                    Image(systemName: "checkmark").font(.caption.bold())
                }
                Text(title).font(.subheadline.bold())
            }
            // 選択中は分析の指標チップと同じ黒。朱の面は主ボタンに取っておく（ui-spec 1章）。
            .foregroundStyle(isSelected ? Color.liftraOnPrimary : Color.liftraInk)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(isSelected ? Color.liftraInk : Color.liftraSurfaceSunken, in: Capsule())
            .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

import SwiftUI

/// 記録のあるすべての種目（Issue #84, #81）。停滞の週数を並べ、伸び悩んでいる種目に気づけるようにする。
struct ExerciseListView: View {
    let items: [AnalyticsExerciseItem]

    var body: some View {
        List(items) { item in
            NavigationLink(value: AnalyticsRoute.exercise(item.id)) {
                ExerciseSummaryText(item: item)
                    .padding(.vertical, Spacing.xs)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.liftraBackground)
        .navigationTitle("All Exercises")
        .navigationBarTitleDisplayMode(.inline)
    }
}

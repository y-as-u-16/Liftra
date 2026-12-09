import SwiftUI

/// 成長グラフの種目を選ぶ。種目が多くても探せるよう、メニューではなく検索付きの一覧にする。
struct ExercisePickerView: View {
    let viewModel: AnalyticsViewModel
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var filtered: [TrainedExercise] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return viewModel.trainedExercises }
        return viewModel.trainedExercises.filter { $0.exerciseName.localizedStandardContains(trimmed) }
    }

    var body: some View {
        List(filtered, id: \.exerciseID) { exercise in
            Button {
                Task { await viewModel.selectExercise(exercise.exerciseID) }
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.exerciseName).foregroundStyle(Color.primary)
                        Text("\(exercise.workingSetCount) sets")
                            .font(.subheadline)
                            .foregroundStyle(Color.liftraSecondaryText)
                    }
                    Spacer()
                    if exercise.exerciseID == viewModel.selectedExerciseID {
                        Image(systemName: "checkmark").fontWeight(.semibold)
                    }
                }
                .frame(minHeight: Layout.minTapTarget)
            }
            .accessibilityAddTraits(exercise.exerciseID == viewModel.selectedExerciseID ? .isSelected : [])
        }
        .scrollContentBackground(.hidden)
        .background(Color.liftraBackground)
        .searchable(text: $query)
        .navigationTitle("Exercises")
        .navigationBarTitleDisplayMode(.inline)
    }
}

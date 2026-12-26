import SwiftUI

/// 今日の種目から、次にやるものを選ぶ（Issue #145）。空いているマシンから順に回る人が、一覧をスクロールせずに済むように。
struct ChooseExerciseSheet: View {
    let viewModel: ActiveWorkoutViewModel
    let onChoose: (WorkoutExercise) -> Void
    /// 終えた種目はやり直さないため、今の種目は変えずに一覧だけ動かす。
    let onShow: (WorkoutExercise) -> Void
    let onAddExercise: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            List {
                let toDo = viewModel.workout?.exercisesToDo ?? []
                if !toDo.isEmpty {
                    Section("To Do") {
                        ForEach(toDo) { exercise in
                            ExerciseChoiceRow(
                                exercise: exercise,
                                previous: viewModel.previousOfFirstPlannedSet(for: exercise),
                                isCurrent: exercise.id == viewModel.workout?.activeExerciseID
                            ) { onChoose(exercise) }
                        }
                    }
                }
                let finished = viewModel.workout?.finishedExercises ?? []
                if !finished.isEmpty {
                    Section("Finished Exercises") {
                        ForEach(finished) { exercise in
                            FinishedExerciseRow(exercise: exercise) { onShow(exercise) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.liftraBackground)
            .navigationTitle("Choose Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: onAddExercise) {
                    Label("Add Exercise", systemImage: "plus")
                        .font(.headline)
                        .padding(.horizontal, Spacing.xl)
                        .frame(minHeight: Layout.minTapTarget)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .liftraGlass(tint: Color.liftraSurface.opacity(0.85), isInteractive: true)
                .padding(.bottom, Spacing.s)
            }
        }
        // 大きい文字では半分の高さに1種目しか入らない。
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
    }
}

private struct ExerciseChoiceRow: View {
    let exercise: WorkoutExercise
    let previous: WorkoutSet?
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChoiceRowLayout {
                Text(exercise.exerciseName)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                if let previous, let reps = previous.reps {
                    Text(SetMessages.previous(weightKg: previous.weightKg, reps: reps))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            } trailing: {
                if isCurrent {
                    Text("Current exercise")
                        .font(.caption.bold())
                        .foregroundStyle(Color.liftraVoiceText)
                }
                if !exercise.completedSets.isEmpty {
                    SetCount(exercise: exercise)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }
}

private struct FinishedExerciseRow: View {
    let exercise: WorkoutExercise
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChoiceRowLayout {
                Label(exercise.exerciseName, systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.liftraSecondaryText)
            } trailing: {
                SetCount(exercise: exercise)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Scrolls to this exercise"))
    }
}

private struct SetCount: View {
    let exercise: WorkoutExercise

    var body: some View {
        let done = exercise.completedSets.count
        Text(verbatim: "\(done) / \(exercise.sets.count)")
            .font(.footnote.bold().monospacedDigit())
            .foregroundStyle(Color.liftraSecondaryText)
            .accessibilityLabel(Text("\(done) of \(exercise.sets.count) sets done"))
    }
}

/// 文字が大きいと、横に並べた種目名が数文字で折り返すため縦に積む。
private struct ChoiceRowLayout<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.m))
        layout {
            VStack(alignment: .leading, spacing: 2) { leading }
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) { trailing }
        }
        .frame(minHeight: Layout.minTapTarget)
        .contentShape(Rectangle())
    }
}

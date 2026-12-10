import SwiftUI

/// 種目名の下の「部位 · 器具」。追加シート・一覧・記録画面で表記を揃えるため、ここだけで組む（Issue #80）。
struct ExerciseCaption: View {
    let exercise: Exercise

    var body: some View {
        Text("\(Text(exercise.mainGroup.displayName)) · \(Text(exercise.equipment.displayName))")
            .font(.footnote)
            .foregroundStyle(Color.liftraSecondaryText)
    }
}

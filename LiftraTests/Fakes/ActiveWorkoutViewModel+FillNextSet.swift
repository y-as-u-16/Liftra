@testable import Liftra

extension ActiveWorkoutViewModel {
    /// 表の、次のセットの行に打って離れたとき。打たなかった欄は今の値のまま送る。
    func fillNextSet(weight: String? = nil, reps: String? = nil) async {
        guard let set = workout?.nextSet?.set else { return }
        await updateValues(
            set,
            weightText: weight ?? set.weightKg.map(SetMessages.weightText) ?? "",
            repsText: reps ?? set.reps.map(String.init) ?? ""
        )
    }
}

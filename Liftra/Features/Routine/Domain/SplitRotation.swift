import Foundation

/// 分割法を回す順番。同じメニューを何度でも置ける（上半身A → 下半身 → 上半身B → 下半身 など。Issue #27）。
enum SplitRotation {
    /// 次に行う位置。直近の記録の並びと、順番を後ろにたどった並びが最も長く一致する位置の次を返す。
    /// 同じメニューが何度も出てくるので、直前の1回だけでは順番のどこにいるか決まらない。
    /// - Parameters:
    ///   - rotation: 回す順番。メニューの ID の並び。
    ///   - history: 直近にメニューから行ったトレーニングの、メニューの ID（新しい順）。
    /// - Returns: 次の位置。順番が空なら nil。
    static func nextIndex(in rotation: [UUID], history: [UUID]) -> Int? {
        guard !rotation.isEmpty else { return nil }
        let known = history.filter(rotation.contains)
        guard let last = known.first else { return 0 }

        let count = rotation.count
        let best = rotation.indices
            .filter { rotation[$0] == last }
            .max { matchLength(at: $0, rotation: rotation, history: known) < matchLength(at: $1, rotation: rotation, history: known) }
        guard let position = best else { return 0 }
        return (position + 1) % count
    }

    /// 利用者が「次」を選んだあとの次の位置（Issue #121）。
    /// - Parameter historySinceChoice: 選んだあとに行ったトレーニングの、メニューの ID（新しい順）。
    static func nextIndex(in rotation: [UUID], historySinceChoice: [UUID], chosenIndex: Int) -> Int? {
        guard rotation.indices.contains(chosenIndex) else { return nextIndex(in: rotation, history: historySinceChoice) }
        let known = historySinceChoice.filter(rotation.contains)
        // 順番どおりに進んでいれば、照らし合わせずに選んだ行から数える。
        // 上・下・上・下のように同じ並びがくり返す順番では、照らし合わせると前の方の行と区別できない。
        if let position = advance(from: chosenIndex, in: rotation, by: known.reversed()) { return position }
        // 外れたら、選んだ位置の手前までを順番どおりに行ったものとみなして照らし合わせる。
        let count = rotation.count
        let assumed = (1...count).map { rotation[((chosenIndex - $0) % count + count) % count] }
        return nextIndex(in: rotation, history: known + assumed)
    }

    /// start から performed（古い順）を順番どおりにたどった先の位置。順番と違うメニューを行っていれば nil。
    private static func advance(from start: Int, in rotation: [UUID], by performed: some Sequence<UUID>) -> Int? {
        var position = start
        for routineID in performed {
            guard rotation[position] == routineID else { return nil }
            position = (position + 1) % rotation.count
        }
        return position
    }

    /// position から順番を後ろへたどり、記録と何件続けて一致するか。
    private static func matchLength(at position: Int, rotation: [UUID], history: [UUID]) -> Int {
        let count = rotation.count
        var length = 0
        while length < history.count, length < count * 2 {
            let index = ((position - length) % count + count) % count
            guard rotation[index] == history[length] else { break }
            length += 1
        }
        return length
    }
}

/// 分割法の全体。メニュー（種目の組み合わせ）と、それを回す順番。
struct Split: Equatable, Sendable {
    /// 登録したメニュー。並び順はメニューの一覧の順。
    let routines: [Routine]
    /// 回す順番。同じメニューが何度も出てくることがある。
    let rotation: [Routine]
    /// 回さない設定なら false。そのとき「次」は出さない。
    let isRotationEnabled: Bool
    /// 次に行う、rotation の位置。
    let nextIndex: Int?
    /// メニューごとに最後に行った日。読み込んだ直近の記録より前に行ったメニューは入らない。
    var lastPerformedDates: [UUID: Date] = [:]
    /// 記録をすべて読み込めたなら true。false なら、日付が無いメニューも上限より前に行った可能性がある。
    var coversAllHistory = true

    func lastPerformed(_ routine: Routine) -> Date? {
        lastPerformedDates[routine.id]
    }

    func isNeverPerformed(_ routine: Routine) -> Bool {
        coversAllHistory && lastPerformedDates[routine.id] == nil
    }

    var next: Routine? {
        guard isRotationEnabled else { return nil }
        return nextIndex.flatMap { rotation.indices.contains($0) ? rotation[$0] : nil }
    }

    static let empty = Split(routines: [], rotation: [], isRotationEnabled: true, nextIndex: nil)
}

/// 利用者が選んだ「次」（Issue #121）。予定がずれた日に、記録からの計算より優先する。
struct RotationNextChoice: Codable, Equatable, Sendable {
    /// 選んだ回す順番の位置。
    let index: Int
    /// 選んだときの回す順番。順番を変えたら位置の意味が変わるので、一致するときだけ使う。
    let rotation: [UUID]
    let chosenAt: Date
}

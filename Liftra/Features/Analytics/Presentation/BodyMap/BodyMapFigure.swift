import SwiftUI

/// 全身図の前面と背面。
enum BodySide: CaseIterable {
    case front
    case back

    var title: LocalizedStringResource {
        switch self {
        case .front: "Front View"
        case .back: "Back View"
        }
    }
}

/// 1面分の全身図。陰影は元データの細かいパーツごとに付け、タップは部位ごとにまとめた図形で受ける。
struct BodyMapFigure {
    struct Part {
        /// 部位を持たない頭・手などは nil。体の輪郭として淡く塗る。
        let group: MuscleGroup?
        let path: Path
    }

    struct Layer: Identifiable {
        let group: MuscleGroup
        let path: Path

        var id: MuscleGroup { group }
    }

    /// 輪郭が先、筋肉が後。この順に描くと筋肉が上に重なる。
    let parts: [Part]
    let layers: [Layer]
    let bounds: CGRect

    static let front = BodyMapFigure(paths: BodyMapPathData.front)
    static let back = BodyMapFigure(paths: BodyMapPathData.back)

    static func of(_ side: BodySide) -> BodyMapFigure {
        switch side {
        case .front: front
        case .back: back
        }
    }

    /// 元データの slug を、アプリの部位に割り当てる。内転筋・前脛骨筋はアプリに対応する部位が無いので輪郭扱い。
    static func group(forSlug slug: String) -> MuscleGroup? {
        switch slug {
        case "chest": .chest
        case "abs", "obliques": .core
        case "biceps": .biceps
        case "triceps": .triceps
        case "deltoids": .shoulders
        case "trapezius", "upper-back", "lower-back": .back
        case "quadriceps": .quadriceps
        case "hamstring": .hamstrings
        case "gluteal": .glutes
        case "calves": .calves
        default: nil
        }
    }

    init(paths: [BodyMapPath]) {
        // データは同梱の固定値で、すべて読めることをテストで確かめている。
        let all = paths.compactMap { item in
            (try? SVGPathParser.path(from: item.d)).map { Part(group: Self.group(forSlug: item.slug), path: $0) }
        }
        parts = all.filter { $0.group == nil } + all.filter { $0.group != nil }

        var order: [MuscleGroup] = []
        var merged: [MuscleGroup: Path] = [:]
        for part in parts {
            guard let group = part.group else { continue }
            if merged[group] == nil { order.append(group) }
            merged[group, default: Path()].addPath(part.path)
        }
        layers = order.map { Layer(group: $0, path: merged[$0] ?? Path()) }
        bounds = parts.reduce(CGRect.null) { $0.union($1.path.boundingRect) }
    }

    /// その面で初めて出てくる部位。VoiceOver で同じ部位を前面と背面で2回読ませないために使う。
    static func firstAppearingGroups(on side: BodySide) -> Set<MuscleGroup> {
        let earlier = BodySide.allCases.prefix { $0 != side }
            .flatMap { of($0).layers.map(\.group) }
        return Set(of(side).layers.map(\.group)).subtracting(earlier)
    }

    /// 元データの座標を、表示枠の中央に縦横比を保って収める変換。
    func transform(fitting rect: CGRect) -> CGAffineTransform {
        guard bounds.width > 0, bounds.height > 0 else { return .identity }
        let scale = min(rect.width / bounds.width, rect.height / bounds.height)
        return CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: rect.midX, y: rect.midY))
    }
}

/// 部位ひとつ分の図形。タップを受ける範囲に使う。
struct BodyMapShape: Shape {
    let figure: BodyMapFigure
    let path: Path

    func path(in rect: CGRect) -> Path {
        path.applying(figure.transform(fitting: rect))
    }
}

import SwiftUI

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

/// 1面分の全身図。陰影は元データの細かいパーツごとに付け、タップは筋肉ごとにまとめた図形で受ける。
struct BodyMapFigure {
    struct Part {
        /// 筋肉を持たない頭・手などは nil。体の輪郭として淡く塗る。
        let muscle: Muscle?
        let path: Path
    }

    struct Layer: Identifiable {
        let muscle: Muscle
        let path: Path

        var id: Muscle { muscle }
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

    /// 元データの slug を筋肉に割り当てる。胸と前面の三角筋はここで返す筋肉のまま使わず、`regions` の帯に切り分ける。
    static func muscle(forSlug slug: String) -> Muscle? {
        switch slug {
        case "chest": .midChest
        case "deltoids": .frontDelts
        case "rear-deltoid": .rearDelts
        case "trapezius": .traps
        case "upper-back", "rotator-cuff", "rhomboids": .lats
        case "lower-back": .lowerBack
        case "abs": .abs
        case "obliques": .obliques
        case "biceps": .biceps
        case "triceps": .triceps
        case "forearm": .forearms
        case "quadriceps": .quadriceps
        case "hamstring": .hamstrings
        case "gluteal": .glutes
        case "adductors": .adductors
        case "calves": .calves
        default: nil
        }
    }

    private struct Region {
        let muscle: Muscle
        let areas: [CGRect]
    }

    private static let far: CGFloat = 10_000

    /// 上部の境目と三角筋の前後の境目は MuscleMap の upper-chest・front-deltoid の切り口。胸の中部と下部は大胸筋の下3分の1あたりで分けた。
    private static let regions: [String: [Region]] = [
        "chest": [
            Region(muscle: .upperChest, areas: [rows(-far, 366.7)]),
            Region(muscle: .midChest, areas: [rows(366.7, 400)]),
            Region(muscle: .lowerChest, areas: [rows(400, far)]),
        ],
        "deltoids": [
            Region(muscle: .frontDelts, areas: [columns(231.1, 497.1)]),
            Region(muscle: .sideDelts, areas: [columns(-far, 231.1), columns(497.1, far)]),
        ],
    ]

    private static func rows(_ top: CGFloat, _ bottom: CGFloat) -> CGRect {
        CGRect(x: -far, y: top, width: 2 * far, height: bottom - top)
    }

    private static func columns(_ left: CGFloat, _ right: CGFloat) -> CGRect {
        CGRect(x: left, y: -far, width: right - left, height: 2 * far)
    }

    init(paths: [BodyMapPath]) {
        // データは同梱の固定値で、すべて読めることをテストで確かめている。
        let sources = paths.compactMap { item in
            (try? SVGPathParser.path(from: item.d)).map { (slug: item.slug, path: $0) }
        }
        assert(sources.count == paths.count, "筋肉図のデータに読めないパスがある")

        // 菱形筋は僧帽筋の絵に重ねた図形なので、僧帽筋からくり抜いて重なりを無くす。
        let rhomboids = Self.union(of: sources, slug: "rhomboids")
        let trapezius = Self.union(of: sources, slug: "trapezius")
        let all = sources.flatMap { source -> [Part] in
            switch source.slug {
            case "rhomboids":
                Self.parts(of: source.path.intersection(trapezius), slug: source.slug)
            case "trapezius" where !rhomboids.isEmpty:
                Self.parts(of: source.path.subtracting(rhomboids), slug: source.slug)
            default:
                Self.parts(of: source.path, slug: source.slug)
            }
        }
        parts = all.filter { $0.muscle == nil } + all.filter { $0.muscle != nil }

        var order: [Muscle] = []
        var merged: [Muscle: Path] = [:]
        for part in parts {
            guard let muscle = part.muscle else { continue }
            if merged[muscle] == nil { order.append(muscle) }
            merged[muscle, default: Path()].addPath(part.path)
        }
        layers = order.map { Layer(muscle: $0, path: merged[$0] ?? Path()) }
        bounds = parts.reduce(CGRect.null) { $0.union($1.path.boundingRect) }
    }

    private static func union(of sources: [(slug: String, path: Path)], slug: String) -> Path {
        sources.filter { $0.slug == slug }.reduce(Path()) { $0.union($1.path) }
    }

    private static func parts(of path: Path, slug: String) -> [Part] {
        guard !path.isEmpty else { return [] }
        guard let regions = regions[slug] else {
            return [Part(muscle: muscle(forSlug: slug), path: path)]
        }
        return regions.compactMap { region in
            let clipped = path.intersection(Path { area in region.areas.forEach { area.addRect($0) } })
            return clipped.isEmpty ? nil : Part(muscle: region.muscle, path: clipped)
        }
    }

    /// size の枠に合わせて描いた図で、point にある筋肉。重なりは上に描いた方を取る。
    func muscle(at point: CGPoint, in size: CGSize) -> Muscle? {
        let inFigure = point.applying(transform(fitting: CGRect(origin: .zero, size: size)).inverted())
        return layers.last { $0.path.contains(inFigure) }?.muscle
    }

    func transform(fitting rect: CGRect) -> CGAffineTransform {
        guard bounds.width > 0, bounds.height > 0 else { return .identity }
        let scale = min(rect.width / bounds.width, rect.height / bounds.height)
        return CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: rect.midX, y: rect.midY))
    }
}

struct BodyMapShape: Shape {
    let figure: BodyMapFigure
    let path: Path

    func path(in rect: CGRect) -> Path {
        path.applying(figure.transform(fitting: rect))
    }
}

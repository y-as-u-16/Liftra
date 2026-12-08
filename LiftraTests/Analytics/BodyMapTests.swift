import SwiftUI
import Testing
@testable import Liftra

struct SVGPathParserTests {
    @Test func 絶対座標の直線と閉じる命令を読む() throws {
        let path = try SVGPathParser.path(from: "M10 20L30 20 30 40z")

        #expect(path.boundingRect == CGRect(x: 10, y: 20, width: 20, height: 20))
    }

    @Test func 相対座標はひとつ前の点から進み座標が続けば同じ命令を繰り返す() throws {
        let path = try SVGPathParser.path(from: "m10 10l5 0 0 5h-5z")

        #expect(path.boundingRect == CGRect(x: 10, y: 10, width: 5, height: 5))
    }

    @Test func 閉じた後の相対座標は図形の始点から進む() throws {
        let path = try SVGPathParser.path(from: "M10 10h10v10zm5 5")

        #expect(path.currentPoint == CGPoint(x: 15, y: 15))
    }

    @Test func 区切りを省いた数とフラグと指数を通常の書き方と同じに読む() throws {
        // `.5.5` は 0.5 と 0.5、`011` は large-arc=0・sweep=1・x=1、`1e1` は 10。
        let compact = try SVGPathParser.path(from: "M0 0l.5.5a1 1 0 011 1c1e1 0-.5.5 2 2q3-3 4 4z")
        let spaced = try SVGPathParser.path(from: "M 0 0 l 0.5 0.5 a 1 1 0 0 1 1 1 c 10 0 -0.5 0.5 2 2 q 3 -3 4 4 z")

        #expect(compact.description == spaced.description)
    }

    @Test(arguments: [
        // (d, 外接矩形の右端, 下端)。始点 (0,0)・終点 (0,20)・半径 10 の半円は、向きで左右どちらかに膨らむ。
        ("M0 0A10 10 0 0 1 0 20", 10.0, 20.0),
        ("M0 0A10 10 0 0 0 0 20", 0.0, 20.0),
        // 半径が足りないときは、端点を通る大きさまで広げる。
        ("M0 0A1 1 0 0 1 0 20", 10.0, 20.0),
        // 大きい方の弧は、円の大部分を回る。
        ("M0 0A20 20 0 1 1 0 20", 37.3, 20.0),
    ])
    func 円弧は向きと大きさのフラグどおりに膨らむ(d: String, maxX: Double, maxY: Double) throws {
        // 制御点を含まない、線そのものの外接矩形で比べる。
        let box = try SVGPathParser.path(from: d).cgPath.boundingBoxOfPath

        #expect(abs(box.maxX - maxX) < 0.1)
        #expect(box.maxY >= maxY - 0.01)
    }

    @Test(arguments: ["L10 10", "M0 0X5", "M0 0L5", "M0 0 1e999 5", "M0 0a1 1 0 2 1 1 1"])
    func 読めない書き方はエラーにする(d: String) {
        #expect(throws: SVGPathParser.Failure.self) {
            try SVGPathParser.path(from: d)
        }
    }
}

struct BodyMapFigureTests {
    @Test func 同梱の筋肉図データはすべて読める() {
        for item in BodyMapPathData.front + BodyMapPathData.back {
            #expect(throws: Never.self, "\(item.slug)") {
                try SVGPathParser.path(from: item.d)
            }
        }
    }

    @Test func 元データの部位名を筋肉に割り当て対応の無いものだけ輪郭にする() {
        let slugs = Set((BodyMapPathData.front + BodyMapPathData.back).map(\.slug))
        let outlines = slugs.filter { BodyMapFigure.muscle(forSlug: $0) == nil }

        #expect(outlines == ["neck", "knees", "tibialis", "hands", "ankles", "feet", "head", "hair"])
        #expect(BodyMapFigure.muscle(forSlug: "rear-deltoid") == .rearDelts)
        #expect(BodyMapFigure.muscle(forSlug: "rhomboids") == .lats)
        #expect(BodyMapFigure.muscle(forSlug: "forearm") == .forearms)
    }

    @Test func どの筋肉も全身図の前面か背面のどこかに載る() {
        let drawn = BodySide.allCases.flatMap { BodyMapFigure.of($0).layers.map(\.muscle) }

        #expect(Set(drawn) == Set(Muscle.allCases))
    }

    @Test(arguments: BodySide.allCases)
    func 同じ面に同じ筋肉の図形は1つだけ(side: BodySide) {
        let ids = BodyMapFigure.of(side).layers.map(\.id)

        #expect(ids.count == Set(ids).count)
    }

    @Test(arguments: [
        // 左胸の同じ縦線上で、上から上部・中部・下部に分かれる。
        (CGPoint(x: 310, y: 340), Muscle.upperChest),
        (CGPoint(x: 310, y: 385), Muscle.midChest),
        (CGPoint(x: 310, y: 420), Muscle.lowerChest),
        // 左肩は体の内側が前部、外側が中部。
        (CGPoint(x: 245, y: 320), Muscle.frontDelts),
        (CGPoint(x: 215, y: 350), Muscle.sideDelts),
    ])
    func 前面の胸と肩は帯に切り分けた筋肉で受ける(point: CGPoint, muscle: Muscle) {
        let hits = BodyMapFigure.front.layers.filter { $0.path.contains(point) }.map(\.muscle)

        #expect(hits == [muscle])
    }

    @Test func 背面の菱形筋は僧帽筋からくり抜いて広背筋で受ける() {
        let rhomboid = CGPoint(x: 1060, y: 370)
        let hits = BodyMapFigure.back.layers.filter { $0.path.contains(rhomboid) }.map(\.muscle)

        #expect(hits == [.lats])
    }

    @Test func 輪郭のパーツを先に描き筋肉を上に重ねる() {
        for side in BodySide.allCases {
            let muscles = BodyMapFigure.of(side).parts.map(\.muscle)
            let firstMuscle = muscles.firstIndex { $0 != nil } ?? muscles.endIndex

            #expect(muscles[firstMuscle...].allSatisfy { $0 != nil })
        }
    }

    @Test func 表示枠に縦横比を保って中央に収める() {
        let figure = BodyMapFigure.front
        let frame = CGRect(x: 0, y: 0, width: 200, height: 1000)

        let fitted = figure.bounds.applying(figure.transform(fitting: frame))

        #expect(abs(fitted.midX - frame.midX) < 0.01)
        #expect(abs(fitted.midY - frame.midY) < 0.01)
        #expect(fitted.width <= frame.width + 0.01)
        #expect(fitted.height <= frame.height + 0.01)
        #expect(abs(fitted.width / fitted.height - figure.bounds.width / figure.bounds.height) < 0.001)
    }
}

struct BodyMapHitTestTests {
    private let size = CGSize(width: 170, height: 340)

    @Test(arguments: [Muscle.quadriceps, .abs, .biceps])
    func 図の中で筋肉の内側をタップするとその筋肉を返す(muscle: Muscle) throws {
        let figure = BodyMapFigure.front
        let layer = try #require(figure.layers.first { $0.muscle == muscle })
        let transform = figure.transform(fitting: CGRect(origin: .zero, size: size))
        let shape = layer.path.applying(transform)
        let inside = try #require(Self.pointInside(shape))

        #expect(figure.muscle(at: inside, in: size) == muscle)
    }

    @Test func 筋肉の無いところをタップすると何も返さない() {
        #expect(BodyMapFigure.front.muscle(at: CGPoint(x: 1, y: 1), in: size) == nil)
    }

    /// 形の外接矩形を走査して、内側にある最初の点を探す。
    private static func pointInside(_ path: Path) -> CGPoint? {
        let box = path.boundingRect
        for y in stride(from: box.minY, through: box.maxY, by: 1) {
            for x in stride(from: box.minX, through: box.maxX, by: 1) where path.contains(CGPoint(x: x, y: y)) {
                return CGPoint(x: x, y: y)
            }
        }
        return nil
    }
}

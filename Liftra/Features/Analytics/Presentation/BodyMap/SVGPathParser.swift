import SwiftUI

/// SVG の `d` 属性を SwiftUI の `Path` にする。筋肉図のデータが使う命令（M L H V C Q A Z と小文字）だけを扱う。
enum SVGPathParser {
    enum Failure: Error, Equatable {
        case unexpectedCharacter(Int)
        case missingCommand
        case unsupportedCommand(Character)
    }

    static func path(from d: String) throws -> Path {
        var scanner = Scanner(bytes: Array(d.utf8))
        var path = Path()
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var command: UInt8?

        while !scanner.isAtEnd {
            if let next = scanner.command() {
                command = next
            }
            guard let active = command, path.currentPoint != nil || active | 0x20 == UInt8(ascii: "m") else {
                throw Failure.missingCommand
            }
            let isRelative = active >= UInt8(ascii: "a")
            let origin = isRelative ? current : .zero

            switch active | 0x20 {
            case UInt8(ascii: "m"):
                current = try scanner.point(relativeTo: origin)
                subpathStart = current
                path.move(to: current)
                // M の後に続く座標は L として読む（SVG の仕様）。
                command = isRelative ? UInt8(ascii: "l") : UInt8(ascii: "L")
            case UInt8(ascii: "l"):
                current = try scanner.point(relativeTo: origin)
                path.addLine(to: current)
            case UInt8(ascii: "h"):
                current.x = try scanner.number() + origin.x
                path.addLine(to: current)
            case UInt8(ascii: "v"):
                current.y = try scanner.number() + origin.y
                path.addLine(to: current)
            case UInt8(ascii: "c"):
                let control1 = try scanner.point(relativeTo: origin)
                let control2 = try scanner.point(relativeTo: origin)
                current = try scanner.point(relativeTo: origin)
                path.addCurve(to: current, control1: control1, control2: control2)
            case UInt8(ascii: "q"):
                let control = try scanner.point(relativeTo: origin)
                current = try scanner.point(relativeTo: origin)
                path.addQuadCurve(to: current, control: control)
            case UInt8(ascii: "a"):
                let radii = CGSize(width: try scanner.number(), height: try scanner.number())
                let rotation = try scanner.number()
                let largeArc = try scanner.flag()
                let sweep = try scanner.flag()
                let end = try scanner.point(relativeTo: origin)
                EllipticalArc(
                    from: current, to: end, radii: radii,
                    rotationDegrees: rotation, largeArc: largeArc, sweep: sweep
                ).append(to: &path)
                current = end
            case UInt8(ascii: "z"):
                path.closeSubpath()
                current = subpathStart
                command = nil
            default:
                throw Failure.unsupportedCommand(Character(UnicodeScalar(active)))
            }
        }
        return path
    }
}

private struct Scanner {
    let bytes: [UInt8]
    var index = 0

    var isAtEnd: Bool {
        mutating get {
            skipSeparators()
            return index >= bytes.count
        }
    }

    mutating func command() -> UInt8? {
        skipSeparators()
        guard index < bytes.count, Self.isLetter(bytes[index]) else { return nil }
        defer { index += 1 }
        return bytes[index]
    }

    mutating func point(relativeTo origin: CGPoint) throws -> CGPoint {
        let x = try number()
        let y = try number()
        return CGPoint(x: origin.x + x, y: origin.y + y)
    }

    /// 円弧のフラグは1文字で区切りが省かれることがある（`a1 1 0 012 3` の `01` は 0 と 1）。
    mutating func flag() throws -> Bool {
        skipSeparators()
        guard index < bytes.count, bytes[index] == UInt8(ascii: "0") || bytes[index] == UInt8(ascii: "1") else {
            throw SVGPathParser.Failure.unexpectedCharacter(index)
        }
        defer { index += 1 }
        return bytes[index] == UInt8(ascii: "1")
    }

    /// `.5.5` のように、2つ目の小数点から次の数が始まる書き方にも対応する。
    mutating func number() throws -> CGFloat {
        skipSeparators()
        let start = index
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") || bytes[index] == UInt8(ascii: "+") {
            index += 1
        }
        var hasDot = false
        var hasDigit = false
        while index < bytes.count {
            let byte = bytes[index]
            if Self.isDigit(byte) {
                hasDigit = true
            } else if byte == UInt8(ascii: "."), !hasDot {
                hasDot = true
            } else {
                break
            }
            index += 1
        }
        if hasDigit, index < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "e") {
            index += 1
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") || bytes[index] == UInt8(ascii: "+") {
                index += 1
            }
            while index < bytes.count, Self.isDigit(bytes[index]) { index += 1 }
        }
        guard hasDigit, let value = Double(String(decoding: bytes[start..<index], as: UTF8.self)), value.isFinite else {
            throw SVGPathParser.Failure.unexpectedCharacter(start)
        }
        return CGFloat(value)
    }

    private mutating func skipSeparators() {
        while index < bytes.count {
            switch bytes[index] {
            case 0x20, 0x2C, 0x09, 0x0A, 0x0D: index += 1
            default: return
            }
        }
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private static func isLetter(_ byte: UInt8) -> Bool {
        let lower = byte | 0x20
        return lower >= UInt8(ascii: "a") && lower <= UInt8(ascii: "z") && lower != UInt8(ascii: "e")
    }
}

/// SVG の円弧（端点で指定）を、中心で指定する形に直して3次ベジェで近似する。
/// 計算は SVG 仕様の付録 https://www.w3.org/TR/SVG11/implnote.html#ArcImplementationNotes に従う。
private struct EllipticalArc {
    let from: CGPoint
    let to: CGPoint
    let radii: CGSize
    let rotationDegrees: CGFloat
    let largeArc: Bool
    let sweep: Bool

    func append(to path: inout Path) {
        guard from != to else { return }
        var rx = abs(radii.width)
        var ry = abs(radii.height)
        guard rx > 0, ry > 0 else {
            path.addLine(to: to)
            return
        }
        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (from.x - to.x) / 2
        let dy = (from.y - to.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy

        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 {
            rx *= lambda.squareRoot()
            ry *= lambda.squareRoot()
        }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coefficient = max(0, numerator / denominator).squareRoot()
        if largeArc == sweep { coefficient = -coefficient }
        let cx1 = coefficient * rx * y1 / ry
        let cy1 = -coefficient * ry * x1 / rx
        let center = CGPoint(
            x: cosPhi * cx1 - sinPhi * cy1 + (from.x + to.x) / 2,
            y: sinPhi * cx1 + cosPhi * cy1 + (from.y + to.y) / 2
        )

        let start = Self.angle(from: CGVector(dx: 1, dy: 0), to: CGVector(dx: (x1 - cx1) / rx, dy: (y1 - cy1) / ry))
        var delta = Self.angle(
            from: CGVector(dx: (x1 - cx1) / rx, dy: (y1 - cy1) / ry),
            to: CGVector(dx: (-x1 - cx1) / rx, dy: (-y1 - cy1) / ry)
        )
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(segments)
        let handle = 4 / 3 * tan(step / 4)

        func point(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + rx * cosPhi * cos(angle) - ry * sinPhi * sin(angle),
                y: center.y + rx * sinPhi * cos(angle) + ry * cosPhi * sin(angle)
            )
        }
        func derivative(_ angle: CGFloat) -> CGVector {
            CGVector(
                dx: -rx * cosPhi * sin(angle) - ry * sinPhi * cos(angle),
                dy: -rx * sinPhi * sin(angle) + ry * cosPhi * cos(angle)
            )
        }

        for segment in 0..<segments {
            let a1 = start + CGFloat(segment) * step
            let a2 = a1 + step
            let p1 = point(a1)
            let p2 = segment == segments - 1 ? to : point(a2)
            let d1 = derivative(a1)
            let d2 = derivative(a2)
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + handle * d1.dx, y: p1.y + handle * d1.dy),
                control2: CGPoint(x: p2.x - handle * d2.dx, y: p2.y - handle * d2.dy)
            )
        }
    }

    private static func angle(from u: CGVector, to v: CGVector) -> CGFloat {
        atan2(u.dx * v.dy - u.dy * v.dx, u.dx * v.dx + u.dy * v.dy)
    }
}

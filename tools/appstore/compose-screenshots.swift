import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// App Store 6.9インチ必須サイズ
let W = 1320.0, H = 2868.0

struct Shot {
    let file: String
    let caption: String
    let sub: String
}

let args = CommandLine.arguments
guard args.count >= 4 else {
    print("usage: compose <srcDir> <outDir> <ja|en>")
    exit(1)
}
let srcDir = args[1], outDir = args[2], lang = args[3]

// 1枚目は見た目で目を引く筋肉マップ。2枚目以降は App Store の説明文
// （fastlane/metadata/ja/description.txt）の見出しの順に合わせる。
let ja = [
    Shot(file: "01-musclemap", caption: "鍛えた部位がひと目でわかる",
         sub: "筋肉マップで足りない部位に気づける"),
    Shot(file: "02-split", caption: "自分の分割法で続ける",
         sub: "テンプレートからすぐ始められる"),
    Shot(file: "03-workout", caption: "前回を見ながら1セットずつ",
         sub: "休憩タイマーはロック画面にも"),
    Shot(file: "04-history", caption: "続けた日がカレンダーに残る",
         sub: "その日の内容もすぐ振り返れる"),
    Shot(file: "05-analytics", caption: "成長がグラフで見える",
         sub: "推定1RM・自己ベスト・部位ごとのセット数"),
    Shot(file: "06-siri", caption: "Siriに話して記録",
         sub: "「Liftraでベンチプレスを記録」"),
]
let en = [
    Shot(file: "01-musclemap", caption: "See every muscle you train",
         sub: "Spot the ones you're missing on the muscle map"),
    Shot(file: "02-split", caption: "Train your own split",
         sub: "Start from a template in seconds"),
    Shot(file: "03-workout", caption: "Log with last time in view",
         sub: "Rest timer on your Lock Screen"),
    Shot(file: "04-history", caption: "Every session on a calendar",
         sub: "Look back at any day"),
    Shot(file: "05-analytics", caption: "See yourself get stronger",
         sub: "Estimated 1RM, PRs and sets per muscle"),
    Shot(file: "06-siri", caption: "Log sets with Siri",
         sub: "“Log Bench Press in Liftra”"),
]
let shots = lang == "ja" ? ja : en

// アプリの墨色（LiftraInk）を基調にする。
let topColor = NSColor(srgbRed: 0.204, green: 0.204, blue: 0.227, alpha: 1)
let bottomColor = NSColor(srgbRed: 0.090, green: 0.094, blue: 0.110, alpha: 1)

var failures: [String] = []
for shot in shots {
    let srcPath = "\(srcDir)/\(shot.file).png"
    guard let src = NSImage(contentsOfFile: srcPath) else {
        print("missing: \(srcPath)")
        failures.append(shot.file)
        continue
    }

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H),
        // 描画用。alpha 付きでないと NSGraphicsContext が作れないため、
        // 不透明化は書き出し直前に行う。
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { exit(1) }
    rep.size = NSSize(width: W, height: H)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { exit(1) }

    NSGradient(starting: topColor, ending: bottomColor)?
        .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)

    let para = NSMutableParagraphStyle()
    para.alignment = .center
    para.lineSpacing = 8

    let title = NSAttributedString(string: shot.caption, attributes: [
        .font: NSFont.systemFont(ofSize: 84, weight: .bold),
        .foregroundColor: NSColor.white,
        .paragraphStyle: para,
    ])
    let subtitle = NSAttributedString(string: shot.sub, attributes: [
        .font: NSFont.systemFont(ofSize: 44, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.75),
        .paragraphStyle: para,
    ])

    let margin = 80.0
    let textW = W - margin * 2
    let titleH = title.boundingRect(
        with: NSSize(width: textW, height: 500), options: [.usesLineFragmentOrigin]
    ).height
    let subH = subtitle.boundingRect(
        with: NSSize(width: textW, height: 300), options: [.usesLineFragmentOrigin]
    ).height

    let titleTop = 130.0
    title.draw(
        with: NSRect(x: margin, y: H - titleTop - titleH, width: textW, height: titleH),
        options: [.usesLineFragmentOrigin]
    )
    subtitle.draw(
        with: NSRect(
            x: margin, y: H - titleTop - titleH - 28 - subH, width: textW, height: subH
        ),
        options: [.usesLineFragmentOrigin]
    )

    // 端末画面（角丸＋影付き）
    let deviceW = W * 0.82
    let scale = deviceW / W
    let deviceH = H * scale
    let deviceX = (W - deviceW) / 2
    let captionBottom = H - titleTop - titleH - 28 - subH
    let gap = 90.0
    let deviceY = captionBottom - gap - deviceH

    let radius = 58.0 * scale * 2.4
    let frame = NSRect(x: deviceX, y: deviceY, width: deviceW, height: deviceH)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -18), blur: 46,
        color: NSColor.black.withAlphaComponent(0.45).cgColor
    )
    let path = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)
    NSColor.white.setFill()
    path.fill()
    ctx.restoreGState()

    ctx.saveGState()
    path.addClip()
    src.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1.0)
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    // App Store Connect はアルファ付き PNG を拒否する。
    // noneSkipLast のコンテキストへ描き直してアルファを落とす。
    guard let cg = rep.cgImage,
          let opaqueCtx = CGContext(
              data: nil, width: Int(W), height: Int(H),
              bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          ) else {
        print("context failed: \(shot.file)")
        failures.append(shot.file)
        continue
    }
    opaqueCtx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
    guard let flat = opaqueCtx.makeImage() else {
        print("flatten failed: \(shot.file)")
        failures.append(shot.file)
        continue
    }

    // NSBitmapImageRep を経由すると alpha 情報が復活するため、
    // CGImage を CGImageDestination で直接書き出す。
    let dest = "\(outDir)/\(shot.file).png"
    guard let destination = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: dest) as CFURL, "public.png" as CFString, 1, nil
    ) else {
        print("destination failed: \(shot.file)")
        failures.append(shot.file)
        continue
    }
    let props: [CFString: Any] = [kCGImagePropertyHasAlpha: false]
    CGImageDestinationAddImage(destination, flat, props as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
        print("write failed: \(shot.file)")
        failures.append(shot.file)
        continue
    }
    print("wrote \(dest)")
}

// 1枚でも欠けたまま成功で終わると、欠けたセットがそのまま ASC に上がってしまう。
guard failures.isEmpty else {
    print("作れなかった画像: \(failures.joined(separator: ", "))")
    exit(1)
}

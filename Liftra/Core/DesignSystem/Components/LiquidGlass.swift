import SwiftUI

/// 中身の上に浮かぶ操作（写真の上のボタン、下部パネル）の面。カードや一覧の中の部品には使わない（HIG の Liquid Glass の考え方）。
/// 対応 OS が iOS 18 からのため、iOS 26 より前は同じ形のすりガラスで代える。押したときの反応（isInteractive）は iOS 26 だけ。
extension View {
    @ViewBuilder
    func liftraGlass<S: InsettableShape>(in shape: S, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(isInteractive), in: shape)
        } else {
            // 色を落とすと、色付きの面に合わせた文字色がすりガラスの上で読めなくなる。
            background {
                shape.fill(.regularMaterial)
                if let tint { shape.fill(tint) }
            }
            .overlay(shape.strokeBorder(Color.liftraHairline, lineWidth: 0.5))
        }
    }

    func liftraGlass(tint: Color? = nil, isInteractive: Bool = false) -> some View {
        liftraGlass(in: Capsule(), tint: tint, isInteractive: isInteractive)
    }
}

import SwiftUI

/// 画面の上に浮かぶ操作（ボタン・メニュー・下部パネル）の面。カードなどの中身には使わない（HIG の Liquid Glass の考え方）。
/// 対応 OS が iOS 18 からのため、iOS 26 より前は同じ形のすりガラスで代える。
extension View {
    @ViewBuilder
    func liftraGlass<S: Shape>(in shape: S, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(isInteractive), in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Color.liftraHairline, lineWidth: 0.5))
        }
    }

    func liftraGlass(tint: Color? = nil, isInteractive: Bool = false) -> some View {
        liftraGlass(in: Capsule(), tint: tint, isInteractive: isInteractive)
    }
}

/// 近くに並ぶガラスをまとめて描く。iOS 26 では形が溶け合い、描画も軽くなる。
struct LiftraGlassContainer<Content: View>: View {
    var spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

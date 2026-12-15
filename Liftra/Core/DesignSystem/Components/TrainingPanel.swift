import SwiftUI

struct TrainingPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.colorSchemeContrast) private var contrast

    /// 長いメニュー名や大きい文字では白字が写真の明るい右側まで届くため、右端も暗くしておく。
    private var shadeOpacities: [Double] {
        contrast == .increased ? [0.92, 0.8, 0.7] : [0.88, 0.62, 0.42]
    }

    var body: some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 222, alignment: .bottomLeading)
            .padding(20)
            .foregroundStyle(.white)
            .background {
                GeometryReader { proxy in
                    Image(.trainingCover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topTrailing)
                        .clipped()
                        .overlay {
                            LinearGradient(colors: shadeOpacities.map { .black.opacity($0) },
                                           startPoint: .leading, endPoint: .trailing)
                        }
                        .overlay {
                            LinearGradient(colors: [.clear, .black.opacity(0.95)],
                                           startPoint: .center, endPoint: .bottom)
                        }
                        .accessibilityHidden(true)
                }
            }
            .background(.black)
    }
}

struct TrainingRing: View {
    let count: Int
    let goal: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(Color.liftraSurfaceSunken, lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(1, CGFloat(count) / CGFloat(max(1, goal))))
                .stroke(AngularGradient(colors: [.liftraVoice, .orange, .liftraVoice], center: .center),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .snappy, value: goal)
            Image(systemName: count >= goal ? "checkmark" : "flame.fill")
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(Color.liftraVoice)
        }
        .frame(width: 50, height: 50)
        .padding(4)
        .accessibilityHidden(true)
    }
}

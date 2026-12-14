import SwiftUI

struct TrainingPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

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
                            LinearGradient(colors: [.black.opacity(0.88), .black.opacity(0.56), .black.opacity(0.14)],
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

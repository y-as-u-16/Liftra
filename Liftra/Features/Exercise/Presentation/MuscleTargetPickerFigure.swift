import SwiftUI

/// 全身図の筋肉をタップして効き具合を選ぶ（Issue #75）。1回目で多め、押すたびに弱くなり、少なめの次で外れる。
/// 小さい筋肉は狙いにくく VoiceOver でも形を辿れないため、同じ操作は下の一覧からもできるようにし、図は読み上げから外す。
struct MuscleTargetPickerFigure: View {
    @Binding var targets: [MuscleTarget]
    @State private var lastTapped: Muscle?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            ForEach(BodySide.allCases, id: \.self) { side in
                figure(BodyMapFigure.of(side))
            }
        }
        .sensoryFeedback(.selection, trigger: targets)
        .accessibilityHidden(true)
    }

    // Form の行に部位ごとのボタンを並べるとタップが届かないため、図全体でタップ位置を受けて筋肉を引く。
    private func figure(_ figure: BodyMapFigure) -> some View {
        GeometryReader { proxy in
            Canvas { context, size in
                draw(figure, in: &context, size: size)
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard let muscle = figure.muscle(at: location, in: proxy.size) else { return }
                lastTapped = muscle
                targets = MuscleTarget.cycling(muscle, in: targets)
            }
        }
        .aspectRatio(figure.bounds.width / figure.bounds.height, contentMode: .fit)
        .frame(maxWidth: .infinity)
    }

    private func draw(_ figure: BodyMapFigure, in context: inout GraphicsContext, size: CGSize) {
        let transform = figure.transform(fitting: CGRect(origin: .zero, size: size))
        let emphasis = Dictionary(targets.map { ($0.muscle, $0.emphasis) }, uniquingKeysWith: max)
        let lineScale: CGFloat = contrast == .increased ? 1.6 : 1
        var tappedOutline = Path()
        for part in figure.parts {
            let path = part.path.applying(transform)
            context.fill(path, with: .color(ExerciseMuscleFigure.fill(for: part.muscle, emphasis: emphasis)))
            // 押せる筋肉と押せない頭・手を見分けられるよう、ホームの筋肉マップと同じく筋肉の輪郭は濃くする。
            let stroke = part.muscle == nil ? Color.liftraHairline : Color.liftraTertiary
            context.stroke(path, with: .color(stroke), lineWidth: 0.75 * lineScale)
            if part.muscle != nil, part.muscle == lastTapped {
                tappedOutline.addPath(path)
            }
        }
        // 隣の筋肉に隠れないよう、どこを押したかの輪郭は全部描いた後に重ねる。
        context.stroke(tappedOutline, with: .color(Color.liftraInk), lineWidth: 2 * lineScale)
    }
}

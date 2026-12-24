import CoreTransferable
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// 共有画面に渡す画像。
struct WorkoutShareImage: Transferable {
    let image: UIImage
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("Liftra.png")
    }
}

/// 共有する前の確認画面（Issue #131）。記録を読むだけで、書き換えることはない。
@MainActor
@Observable
final class WorkoutShareViewModel: Identifiable {
    enum State {
        case loading
        case ready(WorkoutShareImage)
        case failed(LocalizedStringResource)
    }

    typealias Renderer = @MainActor (WorkoutShare, WorkoutShareFormat) -> UIImage?

    let id = UUID()
    private(set) var state: State = .loading
    private(set) var share: WorkoutShare?
    var format: WorkoutShareFormat = .post {
        didSet { if format != oldValue { render() } }
    }

    private let workoutID: UUID
    private let dependencies: AppDependencies
    private let renderer: Renderer

    init(workoutID: UUID, dependencies: AppDependencies, renderer: @escaping Renderer = WorkoutShareViewModel.renderCard) {
        self.workoutID = workoutID
        self.dependencies = dependencies
        self.renderer = renderer
    }

    func load() async {
        state = .loading
        do {
            share = try await dependencies.getWorkoutShare.execute(id: workoutID)
            render()
        } catch {
            state = .failed(ErrorMessages.message(for: error))
        }
    }

    private func render() {
        guard let share else { return }
        guard let image = renderer(share, format), let png = image.pngData() else {
            state = .failed("Couldn't create the image.")
            return
        }
        state = .ready(WorkoutShareImage(image: image, png: png))
    }

    static func renderCard(_ share: WorkoutShare, format: WorkoutShareFormat) -> UIImage? {
        let renderer = ImageRenderer(content: WorkoutShareCard(share: share, format: format))
        renderer.scale = WorkoutShareFormat.exportScale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

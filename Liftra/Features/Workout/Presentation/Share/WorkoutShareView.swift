import SwiftUI

/// 共有する画像を確かめてから、iOS 標準の共有画面に渡す（Issue #131）。
struct WorkoutShareView: View {
    @Bindable var viewModel: WorkoutShareViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(Spacing.l)
                .background(Color.liftraBackground)
                .safeAreaInset(edge: .bottom) { controls }
                .navigationTitle("Share Image")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var preview: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
        case .ready(let shareImage):
            Image(uiImage: shareImage.image)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Color.liftraHairline, lineWidth: 0.8))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                .accessibilityLabel(Text(viewModel.share.map(WorkoutShareText.accessibilityDescription) ?? ""))
        case .failed(let message):
            VStack(spacing: Spacing.l) {
                Text(message)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Button("Try Again") { Task { await viewModel.load() } }
                    .buttonStyle(.liftraInk)
            }
            // 大きさの切り替えで失敗すると、読み上げの位置は切り替えに残り、失敗に気づけない。
            .onAppear { AccessibilityNotification.Announcement(String(localized: message)).post() }
        }
    }

    private var controls: some View {
        VStack(spacing: Spacing.l) {
            Picker("Image Size", selection: $viewModel.format) {
                ForEach(WorkoutShareFormat.allCases, id: \.self) { format in
                    Text(format.title).tag(format)
                }
            }
            .pickerStyle(.segmented)
            shareButton
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .background(.bar)
    }

    @ViewBuilder
    private var shareButton: some View {
        if case .ready(let shareImage) = viewModel.state {
            ShareLink(
                item: shareImage,
                preview: SharePreview(viewModel.share?.name ?? "", image: Image(uiImage: shareImage.image))
            ) {
                Label("Share Image", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.liftraPrimary)
        } else {
            Button("Share Image", systemImage: "square.and.arrow.up") {}
                .buttonStyle(.liftraPrimary)
                .disabled(true)
        }
    }
}

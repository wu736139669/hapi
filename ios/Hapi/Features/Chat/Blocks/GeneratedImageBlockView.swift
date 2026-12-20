import AVKit
import Combine
import HapiProtocol
import HapiUI
import QuickLook
import SwiftUI
import UIKit

/// The wire kind stays `generated-image` for all media. MIME, not the tool
/// name or filename, selects the renderer. Reset card state on row reuse.
struct GeneratedImageBlockView: View {
    let block: GeneratedImageBlock
    @Environment(\.chatMedia) private var media

    var body: some View {
        GeneratedMediaCard(block: block, loader: media)
            .id(block.imageId)
    }
}

private struct GeneratedMediaCard: View {
    let loader: GeneratedMediaLoader?
    @State private var content: GeneratedMediaPresentation
    @State private var loadAttempt = 0
    @State private var imageOpen = false
    @State private var previewOpen = false
    @State private var sharePayload: ActivitySharePayload?
    @State private var isSavingMedia = false
    @State private var isPreparingImageShare = false
    @State private var mediaSaveOutcome: ImageSaveOutcome?
    @State private var saveFeedbackTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    init(block: GeneratedImageBlock, loader: GeneratedMediaLoader?) {
        self.loader = loader
        let cached = loader?.cachedImage(for: block.imageId)
        _content = State(initialValue: GeneratedMediaPresentation(block: block, initialImage: cached))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(verbatim: content.block.fileName)
                    .lineLimit(2)
            } icon: {
                Image(systemName: content.kind.icon)
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if let image = content.image {
                Button { imageOpen = true } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 360)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(content.block.fileName)
                .contextMenu {
                    Button {
                        Task { await saveImage(image) }
                    } label: {
                        Label("Save to Photos", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        UIPasteboard.general.image = image
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    Button {
                        Task { await shareImage(image) }
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { imageActions(image) }
                    VStack(alignment: .leading, spacing: 10) { imageActions(image) }
                }

                if let mediaSaveOutcome, mediaSaveOutcome.isError {
                    Text(mediaSaveOutcome.messageKey)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } else if let file = content.file {
                loadedFile(file)
            } else if content.loadFailed {
                Text("Couldn't load media.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Retry", systemImage: "arrow.clockwise") { loadAttempt += 1 }
            } else if loader != nil && (content.kind == .image || content.isLoading) {
                loadingProgressView
            } else if content.kind != .image {
                loadButton
                    .disabled(loader == nil)
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .task(id: loadAttempt) {
            guard let loader, content.kind == .image || loadAttempt > 0 else { return }
            await content.load(using: loader)
        }
        .onDisappear {
            content.pause()
            saveFeedbackTask?.cancel()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { content.pause() }
        }
        .fullScreenCover(isPresented: $imageOpen) {
            if let image = content.image {
                ZoomableImageViewer(
                    image: image,
                    title: content.block.fileName,
                    loadOriginal: originalImageLoader
                )
            }
        }
        .sheet(isPresented: $previewOpen) {
            if let file = content.file {
                NavigationStack {
                    GeneratedMediaPreview(file: file)
                        .navigationTitle(content.block.fileName)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Close") { previewOpen = false }
                            }
                        }
                }
            }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(payload: payload)
        }
    }

    private var originalImageLoader: (@Sendable () async -> ImageExportSource?)? {
        guard let loader else { return nil }
        let imageId = content.block.imageId
        let fileName = content.block.fileName
        let mimeType = content.block.mimeType
        return {
            if let file = try? await loader.file(for: imageId, fileName: fileName, mimeType: mimeType) {
                return .file(file)
            }
            return nil
        }
    }

    @ViewBuilder
    private var loadingProgressView: some View {
        VStack(spacing: 8) {
            if let fraction = content.downloadProgress?.fraction {
                ProgressView(value: fraction)
                    .progressViewStyle(.linear)
            } else {
                ProgressView()
            }

            if let summary = GeneratedMediaProgressFormatter.summary(for: content.downloadProgress) {
                Text(verbatim: summary)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Text("Loading…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private func imageActions(_ image: UIImage) -> some View {
        Button {
            Task { await saveImage(image) }
        } label: {
            Label(
                mediaSaveOutcome == .saved ? "Saved to Photos" : "Save to Photos",
                systemImage: mediaSaveOutcome == .saved ? "checkmark" : "square.and.arrow.down"
            )
        }
        .font(.footnote)
        .disabled(isSavingMedia)

        Button {
            Task { await shareImage(image) }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .font(.footnote)
        .disabled(isPreparingImageShare)
    }

    private func saveImage(_ image: UIImage) async {
        guard !isSavingMedia else { return }
        isSavingMedia = true
        defer { isSavingMedia = false }
        let source = await originalImageLoader?() ?? .image(image)
        let outcome = await PhotoLibraryImageSaver.save(source: source, fallbackImage: image)
        recordSaveOutcome(outcome)
    }

    private func saveVideo(_ file: GeneratedMediaFile) async {
        guard !isSavingMedia else { return }
        isSavingMedia = true
        defer { isSavingMedia = false }
        let outcome = await PhotoLibraryImageSaver.saveVideo(file: file)
        recordSaveOutcome(outcome)
    }

    private func recordSaveOutcome(_ outcome: ImageSaveOutcome) {
        mediaSaveOutcome = outcome
        if outcome == .saved {
            HapiHaptics.success()
        } else if outcome.isError {
            HapiHaptics.warning()
        }
        saveFeedbackTask?.cancel()
        saveFeedbackTask = Task {
            try? await Task.sleep(for: outcome.isError ? .seconds(4) : .seconds(2))
            guard !Task.isCancelled else { return }
            mediaSaveOutcome = nil
        }
    }

    private func shareImage(_ image: UIImage) async {
        guard !isPreparingImageShare else { return }
        isPreparingImageShare = true
        defer { isPreparingImageShare = false }
        let source = await originalImageLoader?() ?? .image(image)
        sharePayload = PhotoLibraryImageSaver.sharePayload(source: source, fallbackImage: image)
    }

    @ViewBuilder
    private var loadButton: some View {
        switch content.kind {
        case .video:
            Button("Load video", systemImage: "play.circle") { loadAttempt += 1 }
        case .audio:
            Button("Load audio", systemImage: "play.circle") { loadAttempt += 1 }
        case .file:
            Button("Prepare download", systemImage: "arrow.down.circle") { loadAttempt += 1 }
        case .image:
            EmptyView()
        }
    }

    @ViewBuilder
    private func loadedFile(_ file: GeneratedMediaFile) -> some View {
        if let player = content.player, let item = player.currentItem {
            VideoPlayer(player: player)
                .frame(height: content.kind == .audio ? 100 : 220)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onReceive(item.publisher(for: \.status)) { status in
                    if status == .failed { content.playbackFailed() }
                }
        }
        if content.playbackUnavailable {
            Text("This media cannot be played on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { fileActions(file) }
            VStack(alignment: .leading, spacing: 12) { fileActions(file) }
        }
        if content.kind == .video, let mediaSaveOutcome, mediaSaveOutcome.isError {
            Text(mediaSaveOutcome.videoMessageKey)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private func fileActions(_ file: GeneratedMediaFile) -> some View {
        if content.kind == .video {
            Button {
                Task { await saveVideo(file) }
            } label: {
                Label(
                    mediaSaveOutcome == .saved ? "Saved to Photos" : "Save to Photos",
                    systemImage: mediaSaveOutcome == .saved ? "checkmark" : "square.and.arrow.down"
                )
            }
            .font(.footnote)
            .disabled(isSavingMedia)

            Button {
                sharePayload = .file(file)
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .font(.footnote)
        } else {
            if content.kind == .file, Self.canPreview(file.url) {
                Button("Preview", systemImage: "doc.text.magnifyingglass") { previewOpen = true }
            }
            Button("Save or share", systemImage: "square.and.arrow.up") { sharePayload = .file(file) }
        }
    }

    private static func canPreview(_ url: URL) -> Bool {
        #if targetEnvironment(macCatalyst)
        // `canPreview` is unavailable in Mac Catalyst; Quick Look on macOS
        // shows a generic file preview for anything it cannot render.
        true
        #else
        QLPreviewController.canPreview(url as NSURL)
        #endif
    }
}

private struct GeneratedMediaPreview: UIViewControllerRepresentable {
    let file: GeneratedMediaFile

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let file: GeneratedMediaFile
        init(file: GeneratedMediaFile) { self.file = file }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            file.url as NSURL
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(file: file) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
}

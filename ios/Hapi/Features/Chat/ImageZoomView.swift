import Photos
import SwiftUI
import UIKit

/// Zoom bounds for the full-screen image viewer. Pure so the drag clamps can
/// be tested without gesture plumbing.
enum ImageZoomMath {
    static let minScale: CGFloat = 1
    static let maxScale: CGFloat = 8

    static func clampedScale(_ value: CGFloat) -> CGFloat {
        min(maxScale, max(minScale, value))
    }

    /// Aspect-fit size of the image inside `container`.
    static func fittedSize(for imageSize: CGSize, in container: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let imageAspect = imageSize.width / imageSize.height
        let containerAspect = container.width / container.height
        if imageAspect > containerAspect {
            return CGSize(width: container.width, height: container.width / imageAspect)
        }
        return CGSize(width: container.height * imageAspect, height: container.height)
    }

    /// Keep the scaled image edges from drifting inside the viewport.
    static func clampedOffset(
        _ offset: CGSize,
        scale: CGFloat,
        imageSize: CGSize,
        container: CGSize
    ) -> CGSize {
        let fitted = fittedSize(for: imageSize, in: container)
        let maxX = max(0, (fitted.width * scale - container.width) / 2)
        let maxY = max(0, (fitted.height * scale - container.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, offset.width)),
            height: min(maxY, max(-maxY, offset.height))
        )
    }
}

/// Original bytes/file to preserve resolution and format when saving or sharing
/// an image; falls back to the decoded `UIImage` when unavailable.
enum ImageExportSource: Sendable {
    case file(GeneratedMediaFile)
    case data(Data, fileName: String, mimeType: String?)
    case image(UIImage)
}

enum ImageSaveOutcome: Equatable, Sendable {
    case saved
    case permissionDenied
    case failed

    var messageKey: LocalizedStringResource {
        switch self {
        case .saved:
            "Saved to Photos"
        case .permissionDenied:
            "Allow Photos access in Settings to save images."
        case .failed:
            "Couldn't save image."
        }
    }

    var videoMessageKey: LocalizedStringResource {
        switch self {
        case .saved:
            "Saved to Photos"
        case .permissionDenied:
            "Allow Photos access in Settings to save videos."
        case .failed:
            "Couldn't save video."
        }
    }

    var isError: Bool {
        self != .saved
    }
}

/// Identifiable payload for `UIActivityViewController` sheets.
struct ActivitySharePayload: Identifiable {
    enum Item {
        case file(GeneratedMediaFile)
        case image(UIImage)
    }

    let id = UUID()
    let item: Item

    static func file(_ file: GeneratedMediaFile) -> Self {
        Self(item: .file(file))
    }

    static func image(_ image: UIImage) -> Self {
        Self(item: .image(image))
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let payload: ActivitySharePayload

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller: UIActivityViewController
        switch payload.item {
        case .file(let file):
            controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
            // Keep the temporary file alive until the share sheet finishes.
            controller.completionWithItemsHandler = { [file] _, _, _, _ in _ = file }
        case .image(let image):
            controller = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        }
        // Supply an anchor when UIKit presents the activity UI as an iPad popover.
        controller.popoverPresentationController?.sourceView = controller.view
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Saves chat images to the iOS Photo Library (add-only permission) and builds
/// share payloads without losing original resolution when raw bytes exist.
enum PhotoLibraryImageSaver {
    /// Requires `NSPhotoLibraryAddUsageDescription` in `Info.plist`.
    static func save(
        source: ImageExportSource,
        fallbackImage: UIImage? = nil
    ) async -> ImageSaveOutcome {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return (status == .denied || status == .restricted) ? .permissionDenied : .failed
        }

        do {
            try await performPhotoSave(source: source)
            return .saved
        } catch {
            // Photos can reject uncommon container bytes (e.g. some WebP variants)
            // even when UIImage decoded them; fall back to saving the decoded image.
            if let fallbackImage, case .image = source {
                return .failed
            } else if let fallbackImage {
                do {
                    try await performPhotoSave(source: .image(fallbackImage))
                    return .saved
                } catch {
                    return .failed
                }
            }
            return .failed
        }
    }

    /// Saves a downloaded video file directly to the iOS Photo Library
    /// (add-only permission). Requires `NSPhotoLibraryAddUsageDescription`.
    static func saveVideo(file: GeneratedMediaFile) async -> ImageSaveOutcome {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return (status == .denied || status == .restricted) ? .permissionDenied : .failed
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: file.url, options: nil)
            }
            return .saved
        } catch {
            return .failed
        }
    }

    static func sharePayload(
        source: ImageExportSource,
        fallbackImage: UIImage
    ) -> ActivitySharePayload {
        switch source {
        case .file(let file):
            return .file(file)
        case .data(let data, let fileName, let mimeType):
            if let staged = try? GeneratedMediaFile(data: data, fileName: fileName, mimeType: mimeType) {
                return .file(staged)
            }
            return .image(fallbackImage)
        case .image(let image):
            return .image(image)
        }
    }

    private static func performPhotoSave(source: ImageExportSource) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            switch source {
            case .file(let file):
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: file.url, options: nil)
            case .data(let data, let fileName, _):
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                if !fileName.isEmpty {
                    options.originalFilename = fileName
                }
                request.addResource(with: .photo, data: data, options: options)
            case .image(let image):
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
        }
    }
}

/// Full-screen image with pinch zoom, drag panning at >1x, double-tap zoom,
/// and Save to Photos / Copy / Share actions. Used by generated media,
/// user-message attachments, and file previews.
struct ZoomableImageViewer: View {
    let image: UIImage
    let title: String
    let loadOriginal: (@Sendable () async -> ImageExportSource?)?

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var isSaving = false
    @State private var isPreparingShare = false
    @State private var saveOutcome: ImageSaveOutcome?
    @State private var copied = false
    @State private var sharePayload: ActivitySharePayload?
    @State private var feedbackDismissTask: Task<Void, Never>?

    init(
        image: UIImage,
        title: String,
        loadOriginal: (@Sendable () async -> ImageExportSource?)? = nil
    ) {
        self.image = image
        self.title = title
        self.loadOriginal = loadOriginal
    }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.size
            ZStack {
                Color.black.ignoresSafeArea()
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(magnification(container: container))
                    .simultaneousGesture(drag(container: container))
                    .onTapGesture(count: 2) {
                        toggleZoom(container: container)
                    }
                    .accessibilityLabel(Text(verbatim: title))
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .padding(.top, 4)
                .padding(.trailing, 8)
                .accessibilityLabel("Close")
            }
            .overlay(alignment: .bottom) {
                bottomActionBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }
        }
        .statusBarHidden()
        .onDisappear {
            feedbackDismissTask?.cancel()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(payload: payload)
        }
    }

    private var bottomActionBar: some View {
        VStack(spacing: 10) {
            if let saveOutcome {
                HStack(spacing: 6) {
                    Image(systemName: saveOutcome.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(saveOutcome.isError ? Color.orange : Color.green)
                    Text(saveOutcome.messageKey)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black.opacity(0.75), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: 20) {
                Button {
                    Task { await saveToPhotos() }
                } label: {
                    HStack(spacing: 6) {
                        if isSaving {
                            ProgressView()
                                .tint(.white)
                                .controlSize(.small)
                        } else {
                            Image(systemName: saveOutcome == .saved ? "checkmark" : "square.and.arrow.down")
                        }
                        Text(saveOutcome == .saved ? "Saved to Photos" : "Save to Photos")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .disabled(isSaving)

                Divider()
                    .frame(height: 18)
                    .overlay(.white.opacity(0.25))

                Button {
                    UIPasteboard.general.image = image
                    HapiHaptics.light()
                    copied = true
                    scheduleFeedbackReset()
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Copy")

                Divider()
                    .frame(height: 18)
                    .overlay(.white.opacity(0.25))

                Button {
                    Task { await openShareSheet() }
                } label: {
                    Group {
                        if isPreparingShare {
                            ProgressView()
                                .tint(.white)
                                .controlSize(.small)
                        } else {
                            Image(systemName: "square.and.arrow.up")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
                }
                .disabled(isPreparingShare)
                .accessibilityLabel("Share")
            }
            .padding(.horizontal, 6)
            .background(.black.opacity(0.68), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
        .animation(.easeInOut(duration: 0.2), value: saveOutcome)
    }

    private func resolveExportSource() async -> ImageExportSource {
        if let loadOriginal, let original = await loadOriginal() {
            return original
        }
        return .image(image)
    }

    private func saveToPhotos() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let source = await resolveExportSource()
        let outcome = await PhotoLibraryImageSaver.save(source: source, fallbackImage: image)
        saveOutcome = outcome
        if outcome == .saved {
            HapiHaptics.success()
        } else if outcome.isError {
            HapiHaptics.warning()
        }
        scheduleFeedbackReset(delay: outcome.isError ? .seconds(4) : .seconds(2))
    }

    private func openShareSheet() async {
        guard !isPreparingShare else { return }
        isPreparingShare = true
        defer { isPreparingShare = false }
        let source = await resolveExportSource()
        sharePayload = PhotoLibraryImageSaver.sharePayload(source: source, fallbackImage: image)
    }

    private func scheduleFeedbackReset(delay: Duration = .seconds(2)) {
        feedbackDismissTask?.cancel()
        feedbackDismissTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            saveOutcome = nil
            copied = false
        }
    }

    private func magnification(container: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = ImageZoomMath.clampedScale(lastScale * value.magnification)
                offset = ImageZoomMath.clampedOffset(
                    offset,
                    scale: scale,
                    imageSize: image.size,
                    container: container
                )
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= ImageZoomMath.minScale {
                    resetZoom()
                } else {
                    offset = ImageZoomMath.clampedOffset(
                        offset,
                        scale: scale,
                        imageSize: image.size,
                        container: container
                    )
                    lastOffset = offset
                }
            }
    }

    private func drag(container: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > ImageZoomMath.minScale else { return }
                offset = ImageZoomMath.clampedOffset(
                    CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    ),
                    scale: scale,
                    imageSize: image.size,
                    container: container
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func toggleZoom(container: CGSize) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if scale > ImageZoomMath.minScale {
                resetZoom()
            } else {
                scale = 2.5
                lastScale = 2.5
                offset = ImageZoomMath.clampedOffset(
                    .zero,
                    scale: scale,
                    imageSize: image.size,
                    container: container
                )
                lastOffset = offset
            }
        }
    }

    private func resetZoom() {
        scale = ImageZoomMath.minScale
        lastScale = ImageZoomMath.minScale
        offset = .zero
        lastOffset = .zero
    }
}

import CoreGraphics
import HapiClient
import HapiProtocol
import SwiftUI
import UIKit

/// One user-bubble attachment: image mimes with a decodable `previewUrl`
/// data URL render a thumbnail (web `MessageAttachments` split); everything
/// else — plus decode failures — falls back to the filename chip. Port of
/// the Android `AttachmentView`/`rememberPreviewImage`.
///
/// Mobile-authored previews are ≤ 512 px JPEGs, but web-authored ones embed
/// the full original (up to 5 MB), so the decode downsamples to 512 px and
/// runs off the main actor.
/// Shared bounded decoded-thumbnail cache for user-bubble image attachments so
/// recycled transcript cells render immediately without flashing a placeholder.
@MainActor
final class AttachmentPreviewCache {
    static let shared = AttachmentPreviewCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 80
        cache.totalCostLimit = 30 * 1024 * 1024
    }

    func image(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: UIImage, forKey key: String) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height }
            ?? Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: key as NSString, cost: max(1, cost))
    }
}

struct AttachmentPreviewView: View {
    let attachment: AttachmentMetadata

    private enum Phase: Equatable {
        /// Decode still running — render a sized neutral placeholder.
        case loading

        case ready(UIImage)

        /// Not a data URL / undecodable — fall back to the filename chip.
        case unavailable
    }

    /// Keyed by `cacheKey` so recycled hosting cells never display another
    /// attachment's decoded phase.
    @State private var decoded: (key: String, phase: Phase)?
    @State private var imageOpen = false
    @State private var sharePayload: ActivitySharePayload?
    @State private var saveErrorOutcome: ImageSaveOutcome?

    private static func cacheKey(id: String, previewUrl: String) -> String {
        id.isEmpty ? "preview-\(previewUrl.hashValue)" : "\(id)#\(previewUrl.count)"
    }

    private var currentPhase: Phase {
        guard attachment.mimeType.hasPrefix("image/"),
              let previewUrl = attachment.previewUrl else {
            return .unavailable
        }
        let key = Self.cacheKey(id: attachment.id, previewUrl: previewUrl)
        if let cached = AttachmentPreviewCache.shared.image(forKey: key) {
            return .ready(cached)
        }
        if let decoded, decoded.key == key {
            return decoded.phase
        }
        return .loading
    }

    var body: some View {
        let phase = currentPhase
        Group {
            if !attachment.mimeType.hasPrefix("image/") || attachment.previewUrl == nil {
                AttachmentChipView(attachment: attachment)
            } else {
                switch phase {
                case .ready(let image):
                    Button {
                        imageOpen = true
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: attachment.filename))
                    .contextMenu {
                        Button {
                            Task {
                                let source = await originalSourceLoader?() ?? .image(image)
                                let outcome = await PhotoLibraryImageSaver.save(source: source, fallbackImage: image)
                                if outcome.isError { saveErrorOutcome = outcome }
                            }
                        } label: {
                            Label("Save to Photos", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            UIPasteboard.general.image = image
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                        Button {
                            Task {
                                let source = await originalSourceLoader?() ?? .image(image)
                                sharePayload = PhotoLibraryImageSaver.sharePayload(source: source, fallbackImage: image)
                            }
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                case .loading:
                    // Sized placeholder while decoding keeps the bubble from
                    // jumping.
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.background.opacity(0.4))
                        .frame(width: 120, height: 90)
                        .task(id: attachment.previewUrl) {
                            await decode()
                        }
                case .unavailable:
                    AttachmentChipView(attachment: attachment)
                }
            }
        }
        .fullScreenCover(isPresented: $imageOpen) {
            if case .ready(let image) = currentPhase {
                ZoomableImageViewer(
                    image: image,
                    title: attachment.filename,
                    loadOriginal: originalSourceLoader
                )
            }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(payload: payload)
        }
        .alert(
            saveErrorOutcome?.messageKey ?? "Couldn't save image.",
            isPresented: Binding(
                get: { saveErrorOutcome != nil },
                set: { if !$0 { saveErrorOutcome = nil } }
            )
        ) {
            Button("Close", role: .cancel) {}
        }
    }

    private var originalSourceLoader: (@Sendable () async -> ImageExportSource?)? {
        guard let previewUrl = attachment.previewUrl else { return nil }
        let fileName = attachment.filename
        let mimeType = attachment.mimeType
        return {
            await Task.detached(priority: .utility) {
                guard let bytes = AttachmentPolicy.bytesFromDataUrl(previewUrl) else { return nil }
                return ImageExportSource.data(bytes, fileName: fileName, mimeType: mimeType)
            }.value
        }
    }

    private func decode() async {
        guard let previewUrl = attachment.previewUrl else {
            return
        }
        let key = Self.cacheKey(id: attachment.id, previewUrl: previewUrl)
        if let cached = AttachmentPreviewCache.shared.image(forKey: key) {
            decoded = (key, .ready(cached))
            return
        }
        // Nonisolated async helper — runs off the main actor.
        let decodedCGImage = await Self.decodeImage(previewUrl: previewUrl)
        guard !Task.isCancelled else { return }
        if let decodedCGImage {
            let image = UIImage(cgImage: decodedCGImage, scale: 1, orientation: .up)
            AttachmentPreviewCache.shared.store(image, forKey: key)
            decoded = (key, .ready(image))
        } else {
            decoded = (key, .unavailable)
        }
    }

    private nonisolated static func decodeImage(previewUrl: String) async -> CGImage? {
        guard let bytes = AttachmentPolicy.bytesFromDataUrl(previewUrl) else { return nil }
        return AttachmentPreparer.decodeDownsampled(
            bytes,
            maxDimension: AttachmentPolicy.previewMaxDimension
        )
    }
}

/// Filename chip fallback (also the non-image rendering).
struct AttachmentChipView: View {
    let attachment: AttachmentMetadata

    var body: some View {
        Label(
            attachment.filename,
            systemImage: attachment.mimeType.hasPrefix("image/") ? "photo" : "paperclip"
        )
        .font(.caption)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
    }
}

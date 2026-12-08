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

    @State private var phase: Phase
    @State private var imageOpen = false

    init(attachment: AttachmentMetadata) {
        self.attachment = attachment
        if attachment.mimeType.hasPrefix("image/"),
           let previewUrl = attachment.previewUrl,
           let cached = AttachmentPreviewCache.shared.image(forKey: Self.cacheKey(id: attachment.id, previewUrl: previewUrl)) {
            _phase = State(initialValue: .ready(cached))
        } else {
            _phase = State(initialValue: .loading)
        }
    }

    private static func cacheKey(id: String, previewUrl: String) -> String {
        id.isEmpty ? "preview-\(previewUrl.hashValue)" : "\(id)#\(previewUrl.count)"
    }

    var body: some View {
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
            if case .ready(let image) = phase {
                ZoomableImageViewer(image: image, title: attachment.filename)
            }
        }
    }

    private func decode() async {
        guard let previewUrl = attachment.previewUrl else {
            phase = .unavailable
            return
        }
        let key = Self.cacheKey(id: attachment.id, previewUrl: previewUrl)
        if let cached = AttachmentPreviewCache.shared.image(forKey: key) {
            phase = .ready(cached)
            return
        }
        // Nonisolated async helper — runs off the main actor.
        let decoded = await Self.decodeImage(previewUrl: previewUrl)
        if let decoded {
            let image = UIImage(cgImage: decoded, scale: 1, orientation: .up)
            AttachmentPreviewCache.shared.store(image, forKey: key)
            phase = .ready(image)
        } else {
            phase = .unavailable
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

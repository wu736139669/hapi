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
struct AttachmentPreviewView: View {
    let attachment: AttachmentMetadata

    private enum Phase: Equatable {
        /// Decode still running — render a sized neutral placeholder.
        case loading

        case ready(UIImage)

        /// Not a data URL / undecodable — fall back to the filename chip.
        case unavailable
    }

    @State private var phase: Phase = .loading
    @State private var imageOpen = false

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
        // Nonisolated async helper — runs off the main actor.
        let decoded = await Self.decodeImage(previewUrl: previewUrl)
        if let decoded {
            phase = .ready(UIImage(cgImage: decoded, scale: 1, orientation: .up))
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

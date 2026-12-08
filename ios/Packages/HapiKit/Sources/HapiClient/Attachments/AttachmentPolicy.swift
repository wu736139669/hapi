import Foundation

/// Pure sizing/compression policy for composer attachments (A-M3f) — no
/// UIKit/ImageIO types, so every decision runs under `swift test` on macOS.
/// Port of the Android `AttachmentPolicy` (B-M3f); constants and decisions
/// are kept verbatim so the two mobile clients behave identically.
///
/// Wire contract (`rest.md` uploads): `POST /api/sessions/:id/upload` is
/// JSON + base64 with a hard 50 MB decoded limit. Static raster images
/// above ``imageCompressThresholdBytes`` are re-encoded at full original
/// resolution as high-quality JPEG (``compressJPEGQuality``, alpha flattened
/// onto white) and replaced only when the encoded JPEG is smaller (or when
/// the original exceeds ``maxUploadBytes``). Non-image files, animated GIFs,
/// and SVGs always keep their original bytes.
public enum AttachmentPolicy {

    /// Hub upload ceiling (decoded bytes) — `MAX_UPLOAD_BYTES` on the web.
    public static let maxUploadBytes = 50 * 1024 * 1024

    /// Payloads larger than this stream through the hub's chunked upload API
    /// (`/uploads` → `/chunk` → `/finalize`) instead of a single base64 JSON POST.
    public static let chunkedUploadThresholdBytes = 2 * 1024 * 1024

    /// Default chunk size when the hub does not specify one (`DEFAULT_UPLOAD_CHUNK_BYTES`).
    public static let defaultUploadChunkBytes = 4 * 1024 * 1024

    /// Hard per-chunk ceiling enforced by the hub (`UPLOAD_CHUNK_MAX_BYTES`).
    public static let maxUploadChunkBytes = 8 * 1024 * 1024

    /// Static raster images larger than this are candidates for visually
    /// lossless JPEG compression (0 = try all non-empty static images;
    /// preparer keeps the original whenever JPEG is not smaller).
    public static let imageCompressThresholdBytes = 0

    /// Visually lossless JPEG quality for uploaded images (Android: 92/100).
    public static let compressJPEGQuality = 0.92

    /// Longest edge of the thumbnail embedded as `AttachmentMetadata.previewUrl`
    /// (a JPEG data URL). The web embeds the full original (≤ 5 MB) there; a
    /// small thumb keeps `SendMessageRequest` bodies tiny while still giving
    /// every client (web included) something to render in the user bubble.
    public static let previewMaxDimension = 512

    /// JPEG quality for the embedded preview thumbnail (Android: 80/100).
    public static let previewJPEGQuality = 0.80

    /// Heap guard for reading picked content whose provider reports no size:
    /// recompressible images may legitimately exceed 50 MB pre-compression,
    /// everything else stops at the wire cap (see ``readCap(forMimeType:)``).
    public static let maxImageSourceBytes = 192 * 1024 * 1024

    /// Source file ceiling for videos transcoded on-disk before upload
    /// (`AVAssetExportSession` streams from disk so raw bytes never enter RAM).
    public static let maxVideoSourceBytes = 500 * 1024 * 1024

    /// Formats that are safe to decode + re-encode as a still JPEG. GIFs are
    /// excluded (recompression would drop animation) and SVG/unknown types
    /// are not bitmap-decodable — those upload as originals or get rejected.
    private static let recompressibleImageMimes: Set<String> = [
        "image/jpeg",
        "image/jpg",
        "image/png",
        "image/webp",
        "image/heic",
        "image/heif",
        "image/bmp",
    ]

    /// Video container formats that AVFoundation can transcode to H.264 MP4.
    private static let recompressibleVideoMimes: Set<String> = [
        "video/mp4",
        "video/quicktime",
        "video/x-m4v",
        "video/m4v",
        "video/mpeg",
        "video/3gpp",
        "video/3gpp2",
    ]

    /// What the preparer should do with a picked file.
    public enum Plan: Equatable, Sendable {
        /// Upload the original bytes untouched.
        case keepOriginal

        /// Re-encode at full resolution as high-quality JPEG (keeping the
        /// original when the JPEG is not smaller and fits ``maxUploadBytes``).
        case compressImage

        /// Transcode to compact H.264 MP4 (keeping the original when the MP4
        /// is not smaller and fits ``maxUploadBytes``).
        case compressVideo

        /// Over the 50 MB wire cap and not recoverable by compression.
        case reject
    }

    /// Decide the handling for a file of `mimeType` and `sizeBytes`.
    ///
    /// Recompressible images and videos are compressed even when the original
    /// exceeds 50 MB (up to their source caps); the preparer re-checks the
    /// compressed size against the 50 MB wire contract.
    public static func plan(forMimeType mimeType: String, sizeBytes: Int) -> Plan {
        if isRecompressibleImageMime(mimeType), sizeBytes > imageCompressThresholdBytes {
            return .compressImage
        }
        if isRecompressibleVideoMime(mimeType), sizeBytes > 0 {
            return sizeBytes <= maxVideoSourceBytes ? .compressVideo : .reject
        }
        if sizeBytes > maxUploadBytes {
            return .reject
        }
        return .keepOriginal
    }

    /// How many bytes to read at most before giving up on a pick as too large.
    public static func readCap(forMimeType mimeType: String) -> Int {
        if isRecompressibleImageMime(mimeType) {
            return maxImageSourceBytes
        }
        if isRecompressibleVideoMime(mimeType) {
            return maxVideoSourceBytes
        }
        return maxUploadBytes
    }

    public static func isImageMime(_ mimeType: String) -> Bool {
        mimeType.lowercased().hasPrefix("image/")
    }

    public static func isVideoMime(_ mimeType: String) -> Bool {
        mimeType.lowercased().hasPrefix("video/")
    }

    public static func isRecompressibleImageMime(_ mimeType: String) -> Bool {
        recompressibleImageMimes.contains(mimeType.lowercased())
    }

    public static func isRecompressibleVideoMime(_ mimeType: String) -> Bool {
        recompressibleVideoMimes.contains(mimeType.lowercased())
    }

    // The Android policy also carries `sampleSizeFor` (a BitmapFactory
    // `inSampleSize` helper); iOS downscales through ImageIO's
    // `kCGImageSourceThumbnailMaxPixelSize`, which takes the target edge
    // directly, so no power-of-two step exists here.

    /// Final (width, height) with the longest edge clamped to `maxDimension`
    /// (aspect preserved, degenerate edges never collapse below 1).
    public static func scaledDimensions(
        width: Int,
        height: Int,
        maxDimension: Int
    ) -> (width: Int, height: Int) {
        let longest = max(width, height)
        if longest <= maxDimension || longest <= 0 {
            return (width, height)
        }
        let scale = Double(maxDimension) / Double(longest)
        let w = max(Int(Double(width) * scale), 1)
        let h = max(Int(Double(height) * scale), 1)
        return (w, h)
    }

    /// Recompression re-encodes as JPEG, so the advertised filename swaps its
    /// extension to `.jpg` (a `shot.png` upload that is actually JPEG bytes
    /// would confuse the agent reading it from disk).
    public static func compressedFilename(_ original: String) -> String {
        swapExtension(original, to: "jpg")
    }

    /// Video transcoding emits H.264 MP4, so swap the filename extension to `.mp4`.
    public static func compressedVideoFilename(_ original: String) -> String {
        swapExtension(original, to: "mp4")
    }

    private static func swapExtension(_ original: String, to ext: String) -> String {
        guard let dot = original.lastIndex(of: "."), dot != original.startIndex else {
            return "\(original).\(ext)"
        }
        return "\(original[original.startIndex..<dot]).\(ext)"
    }

    /// `data:<mime>;base64,<...>` — the wire `previewUrl` format (web parity).
    public static func dataUrl(mimeType: String, bytes: Data) -> String {
        "data:\(mimeType);base64,\(bytes.base64EncodedString())"
    }

    /// The base64 payload of a data URL, or nil when `url` is not one.
    /// Accepts any `data:*;base64,` head — web previews are `data:image/png`
    /// etc., mobile-authored ones are always JPEG.
    public static func base64FromDataUrl(_ url: String) -> String? {
        guard url.hasPrefix("data:") else { return nil }
        guard let comma = url.firstIndex(of: ",") else { return nil }
        guard url[url.startIndex..<comma].hasSuffix(";base64") else { return nil }
        let payload = String(url[url.index(after: comma)...])
        return payload.isEmpty ? nil : payload
    }

    /// Decoded bytes of a base64 data URL, or nil when unparseable.
    public static func bytesFromDataUrl(_ url: String) -> Data? {
        guard let base64 = base64FromDataUrl(url) else { return nil }
        return Data(base64Encoded: base64)
    }
}

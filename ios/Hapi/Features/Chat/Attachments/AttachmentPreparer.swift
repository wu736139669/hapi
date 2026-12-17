import AVFoundation
import CoreGraphics
import Foundation
import HapiClient
import ImageIO
import UniformTypeIdentifiers

/// Outcome of preparing one picked/captured file for upload.
enum PrepareResult {
    case ready(PreparedAttachment)

    /// Over the 50 MB wire cap (and not recoverable by image compression).
    case tooLarge(filename: String, sizeBytes: Int)

    /// The source would not give us the bytes.
    case unreadable(filename: String)
}

/// Reads picked content into `PreparedAttachment`s ready for
/// `ComposerAttachments.add` (A-M3f). All policy decisions live in the pure
/// `AttachmentPolicy` (HapiClient); this enum supplies the platform parts:
/// security-scoped file reads, ImageIO downscaling (`CGImageSource`
/// thumbnailing honors EXIF orientation), JPEG re-encode, and thumbnail
/// generation. Port of the Android `AttachmentPreparer`.
///
/// Compression stance (matches web & Android): static raster images are
/// re-encoded at full original resolution as high-quality JPEG
/// (`AttachmentPolicy.compressJPEGQuality`, alpha flattened onto white) and
/// replaced only when the encoded JPEG is strictly smaller (or when the
/// original exceeds 50 MB). Non-image files, animated GIFs, and SVGs always
/// keep their original bytes; anything still over 50 MB is rejected.
///
/// Every function is `nonisolated` (enum statics) and the entry points are
/// async, so decode/encode work hops off the main actor at the call site.
enum AttachmentPreparer {

    // MARK: - Entry points

    /// In-memory bytes (photo picker loads, camera captures): apply the
    /// policy and build the prepared attachment.
    static func prepare(data: Data, filename: String, mimeType: String) async -> PrepareResult {
        await prepareBytes(filename: filename, mimeType: mimeType, original: data)
    }

    /// Routes a prepared attachment into the composer's active destination
    /// (chat tray or scratchlist draft) and reports policy/read failures.
    @MainActor
    static func ingest(
        _ result: PrepareResult,
        into interactor: ChatInteractor,
        onPreparingChange: (Bool) -> Void = { _ in }
    ) async {
        switch result {
        case .ready(let prepared):
            if interactor.composerDestination == .scratchlist, let store = interactor.scratchlist {
                onPreparingChange(true)
                defer { onPreparingChange(false) }
                let limits = await store.limits(sessionId: interactor.sessionId)
                let existing = interactor.attachments.scratchlistBudget
                let outcome = await Task.detached(priority: .userInitiated) {
                    ScratchlistAttachmentImport.prepare(
                        data: prepared.bytes,
                        filename: prepared.filename,
                        mimeType: prepared.mimeType,
                        existing: existing,
                        limits: limits
                    )
                }.value
                switch outcome {
                case .ready(let attachment):
                    interactor.attachments.add(
                        PreparedAttachment(
                            filename: attachment.filename,
                            mimeType: attachment.mimeType,
                            bytes: attachment.data,
                            previewBytes: prepared.previewBytes
                        ),
                        toScratchlist: true
                    )
                case .rejected(let message):
                    interactor.reportScratchlistError(message)
                }
            } else {
                interactor.attachments.add(prepared)
            }
        case .tooLarge(let filename, _):
            interactor.postNotice(String(format: String(localized: "%@ is over the 50 MB upload limit"), filename))
        case .unreadable(let filename):
            interactor.postNotice(String(format: String(localized: "Couldn't read %@"), filename))
        }
    }

    /// One `fileImporter` or video pick. The URL is security-scoped; videos
    /// transcode directly from disk via `AVAssetExportSession` without loading
    /// hundreds of MB of raw footage into RAM.
    static func prepare(fileURL: URL) async -> PrepareResult {
        let filename = fileURL.lastPathComponent
        let mimeType = mimeType(forFilename: filename)

        let scoped = fileURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { fileURL.stopAccessingSecurityScopedResource() }
        }

        // Reject before reading when the filesystem already says it's hopeless.
        let statedSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        if let statedSize,
           AttachmentPolicy.plan(forMimeType: mimeType, sizeBytes: statedSize) == .reject {
            return .tooLarge(filename: filename, sizeBytes: statedSize)
        }

        if AttachmentPolicy.isRecompressibleVideoMime(mimeType) {
            return await prepareVideoFile(url: fileURL, filename: filename, mimeType: mimeType, statedSize: statedSize)
        }

        // Large non-image files (PDFs, archives, non-transcoded video) stage
        // directly to a private temp file on disk so chunked upload streams
        // 4 MB slices without loading up to 50 MB into RAM.
        if !AttachmentPolicy.isImageMime(mimeType),
           let statedSize,
           statedSize > AttachmentPolicy.chunkedUploadThresholdBytes {
            return stageFileOnDisk(url: fileURL, filename: filename, mimeType: mimeType, statedSize: statedSize)
        }

        let cap = AttachmentPolicy.readCap(forMimeType: mimeType)
        guard let read = readUpTo(cap: cap, url: fileURL) else {
            return .unreadable(filename: filename)
        }
        if read.overflowed {
            return .tooLarge(filename: filename, sizeBytes: statedSize ?? cap)
        }
        return await prepareBytes(filename: filename, mimeType: mimeType, original: read.bytes)
    }

    // MARK: - Naming helpers (used by the picker UI)

    /// Filename + MIME for a photo-picker item, derived from its content
    /// type (the picker does not expose original filenames).
    static func photoFilename(for type: UTType?) -> (filename: String, mimeType: String) {
        let mime = type?.preferredMIMEType ?? "image/jpeg"
        let ext = type?.preferredFilenameExtension ?? "jpg"
        return ("photo-\(timestamp()).\(ext)", mime)
    }

    /// Filename + MIME for a quick-attached recent screenshot.
    static func screenshotFilename(for type: UTType?) -> (filename: String, mimeType: String) {
        let mime = type?.preferredMIMEType ?? "image/png"
        let ext = type?.preferredFilenameExtension ?? "png"
        return ("screenshot-\(timestamp()).\(ext)", mime)
    }

    /// Filename for a fresh camera capture (always JPEG-encoded by us).
    static func cameraFilename() -> String {
        "camera-\(timestamp()).jpg"
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    private static func mimeType(forFilename filename: String) -> String {
        let ext = (filename as NSString).pathExtension
        guard !ext.isEmpty,
              let type = UTType(filenameExtension: ext.lowercased()),
              let mime = type.preferredMIMEType else {
            return "application/octet-stream"
        }
        return mime
    }

    // MARK: - Capped read

    private struct CappedRead {
        let bytes: Data
        let overflowed: Bool
    }

    /// Read the full file, or stop with `overflowed` once `cap` bytes are
    /// exceeded (64 KB chunks, Android `readUpTo` twin).
    private static func readUpTo(cap: Int, url: URL) -> CappedRead? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var out = Data()
        do {
            while true {
                guard let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty else {
                    break // EOF
                }
                out.append(chunk)
                if out.count > cap {
                    return CappedRead(bytes: Data(), overflowed: true)
                }
            }
        } catch {
            return nil
        }
        return CappedRead(bytes: out, overflowed: false)
    }

    // MARK: - Policy application

    /// Policy application over in-memory bytes (shared by every pick source).
    private static func prepareBytes(filename: String, mimeType: String, original: Data) async -> PrepareResult {
        switch AttachmentPolicy.plan(forMimeType: mimeType, sizeBytes: original.count) {
        case .reject:
            return .tooLarge(filename: filename, sizeBytes: original.count)

        case .keepOriginal:
            return .ready(PreparedAttachment(
                filename: filename,
                mimeType: mimeType,
                bytes: original,
                previewBytes: AttachmentPolicy.isImageMime(mimeType) ? thumbnail(original) : nil
            ))

        case .compressImage:
            if let compressed = recompress(original),
               compressed.count < original.count || original.count > AttachmentPolicy.maxUploadBytes {
                return .ready(PreparedAttachment(
                    filename: AttachmentPolicy.compressedFilename(filename),
                    mimeType: "image/jpeg",
                    bytes: compressed,
                    previewBytes: thumbnail(compressed)
                ))
            }
            // Undecodable or already smaller than our JPEG re-encode: keep the
            // original when it fits the wire cap, reject otherwise (Android parity).
            if original.count <= AttachmentPolicy.maxUploadBytes {
                return .ready(PreparedAttachment(
                    filename: filename,
                    mimeType: mimeType,
                    bytes: original,
                    previewBytes: thumbnail(original)
                ))
            }
            return .tooLarge(filename: filename, sizeBytes: original.count)

        case .compressVideo:
            let ext = (filename as NSString).pathExtension
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("hapi-src-\(UUID().uuidString).\(ext.isEmpty ? "mp4" : ext)")
            defer { try? FileManager.default.removeItem(at: tempURL) }
            if (try? original.write(to: tempURL, options: .atomic)) != nil,
               let compressed = await compressVideoToFile(at: tempURL) {
                if compressed.sizeBytes < original.count || original.count > AttachmentPolicy.maxUploadBytes {
                    return .ready(PreparedAttachment(
                        filename: AttachmentPolicy.compressedVideoFilename(filename),
                        mimeType: "video/mp4",
                        fileURL: compressed.url,
                        sizeBytes: compressed.sizeBytes,
                        previewBytes: nil
                    ))
                }
                try? FileManager.default.removeItem(at: compressed.url)
            }
            if original.count <= AttachmentPolicy.maxUploadBytes {
                return .ready(PreparedAttachment(
                    filename: filename,
                    mimeType: mimeType,
                    bytes: original,
                    previewBytes: nil
                ))
            }
            return .tooLarge(filename: filename, sizeBytes: original.count)
        }
    }

    /// Transcode a picked video file on disk to compact H.264 MP4 and keep the
    /// result staged on disk for chunked streaming upload; falls back to the
    /// original if it is already smaller and fits the 50 MB wire cap.
    private static func prepareVideoFile(
        url: URL,
        filename: String,
        mimeType: String,
        statedSize: Int?
    ) async -> PrepareResult {
        if let compressed = await compressVideoToFile(at: url) {
            if statedSize == nil || compressed.sizeBytes < statedSize! || statedSize! > AttachmentPolicy.maxUploadBytes {
                return .ready(PreparedAttachment(
                    filename: AttachmentPolicy.compressedVideoFilename(filename),
                    mimeType: "video/mp4",
                    fileURL: compressed.url,
                    sizeBytes: compressed.sizeBytes,
                    previewBytes: nil
                ))
            }
            try? FileManager.default.removeItem(at: compressed.url)
        }
        return stageFileOnDisk(url: url, filename: filename, mimeType: mimeType, statedSize: statedSize)
    }

    /// Streams a security-scoped file into a private temporary file (up to the
    /// 50 MB wire cap) so chunked uploads never load the full file into RAM.
    private static func stageFileOnDisk(
        url: URL,
        filename: String,
        mimeType: String,
        statedSize: Int?
    ) -> PrepareResult {
        let cap = AttachmentPolicy.maxUploadBytes
        let ext = (filename as NSString).pathExtension
        let stagedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hapi-upload-\(UUID().uuidString)\(ext.isEmpty ? "" : ".\(ext)")")
        guard let reader = try? FileHandle(forReadingFrom: url) else {
            return .unreadable(filename: filename)
        }
        defer { try? reader.close() }
        FileManager.default.createFile(atPath: stagedURL.path, contents: nil)
        guard let writer = try? FileHandle(forWritingTo: stagedURL) else {
            try? FileManager.default.removeItem(at: stagedURL)
            return .unreadable(filename: filename)
        }
        var total = 0
        do {
            while true {
                guard let chunk = try reader.read(upToCount: 256 * 1024), !chunk.isEmpty else {
                    break
                }
                total += chunk.count
                if total > cap {
                    try? writer.close()
                    try? FileManager.default.removeItem(at: stagedURL)
                    return .tooLarge(filename: filename, sizeBytes: statedSize ?? total)
                }
                try writer.write(contentsOf: chunk)
            }
            try writer.close()
        } catch {
            try? writer.close()
            try? FileManager.default.removeItem(at: stagedURL)
            return .unreadable(filename: filename)
        }
        return .ready(PreparedAttachment(
            filename: filename,
            mimeType: mimeType,
            fileURL: stagedURL,
            sizeBytes: total,
            previewBytes: nil
        ))
    }

    /// Hardware-accelerated H.264 MP4 transcoding via `AVAssetExportSession`.
    /// Tries 720p first for high compression ratio with crisp screen/video text,
    /// stepping down to MediumQuality if the clip is still over 50 MB.
    /// Caller owns the returned temporary file URL.
    private static func compressVideoToFile(at sourceURL: URL) async -> (url: URL, sizeBytes: Int)? {
        let asset = AVURLAsset(url: sourceURL)
        let presets = [AVAssetExportPreset1280x720, AVAssetExportPresetMediumQuality]

        for preset in presets {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("hapi-video-\(UUID().uuidString).mp4")

            session.shouldOptimizeForNetworkUse = true
            let exported: Bool
            if #available(iOS 18.0, macCatalyst 18.0, *) {
                do {
                    try await session.export(to: outputURL, as: .mp4)
                    exported = true
                } catch {
                    exported = false
                }
            } else {
                session.outputURL = outputURL
                session.outputFileType = .mp4
                nonisolated(unsafe) let legacySession = session
                await withCheckedContinuation { continuation in
                    legacySession.exportAsynchronously {
                        continuation.resume()
                    }
                }
                exported = legacySession.status == .completed
            }

            guard exported,
                  let size = (try? outputURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
                  size > 0,
                  size <= AttachmentPolicy.maxUploadBytes else {
                try? FileManager.default.removeItem(at: outputURL)
                continue
            }
            return (url: outputURL, sizeBytes: size)
        }
        return nil
    }

    /// Re-encode at full original resolution as high-quality JPEG (alpha
    /// flattened onto white), or nil when undecodable / still over the cap.
    private static func recompress(_ original: Data) -> Data? {
        guard let encoded = encodeFullResolutionJPEG(
            original,
            quality: AttachmentPolicy.compressJPEGQuality
        ) else {
            return nil
        }
        return encoded.count <= AttachmentPolicy.maxUploadBytes ? encoded : nil
    }

    /// Chip/bubble thumbnail (also the wire `previewUrl` payload); nil when
    /// undecodable.
    static func thumbnail(_ imageBytes: Data) -> Data? {
        encodeScaledJPEG(
            imageBytes,
            maxDimension: AttachmentPolicy.previewMaxDimension,
            quality: AttachmentPolicy.previewJPEGQuality
        )
    }

    // MARK: - ImageIO

    /// Decode at full original pixel dimensions (EXIF orientation applied),
    /// flatten any alpha onto opaque white, and JPEG-encode.
    static func encodeFullResolutionJPEG(_ source: Data, quality: Double) -> Data? {
        guard let imageSource = CGImageSourceCreateWithData(source as CFData, nil),
              CGImageSourceGetCount(imageSource) > 0 else {
            return nil
        }
        let decoded: CGImage?
        if let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? Int,
           let height = properties[kCGImagePropertyPixelHeight] as? Int,
           width > 0, height > 0 {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            ]
            decoded = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
        } else {
            decoded = CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
        }
        guard let cgImage = decoded else {
            return nil
        }
        return encodeJPEG(flattenOntoWhite(cgImage), quality: quality)
    }

    /// Decode + downscale (longest edge ≤ `maxDimension`, EXIF orientation
    /// applied) + JPEG-encode. Nil when the bytes are not a decodable image.
    static func encodeScaledJPEG(_ source: Data, maxDimension: Int, quality: Double) -> Data? {
        guard let imageSource = CGImageSourceCreateWithData(source as CFData, nil),
              CGImageSourceGetCount(imageSource) > 0 else {
            return nil
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
        ]
        guard let scaled = CGImageSourceCreateThumbnailAtIndex(
            imageSource,
            0,
            thumbnailOptions as CFDictionary
        ) else {
            return nil
        }
        return encodeJPEG(flattenOntoWhite(scaled), quality: quality)
    }

    private static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        default:
            return true
        }
    }

    private static func flattenOntoWhite(_ image: CGImage) -> CGImage {
        guard hasAlpha(image) else { return image }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return image
        }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    private static func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            out as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let encodeOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
        ]
        CGImageDestinationAddImage(destination, image, encodeOptions as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    /// Downscale-only decode for rendering `previewUrl` payloads (bubble
    /// thumbnails). Web-authored previews embed the full original (up to
    /// 5 MB), so the decode clamps to `maxDimension` and should be called off
    /// the main actor.
    static func decodeDownsampled(_ bytes: Data, maxDimension: Int) -> CGImage? {
        guard let imageSource = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetCount(imageSource) > 0 else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
        ]
        return CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
    }
}
